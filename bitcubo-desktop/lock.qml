import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pam
import "bitcubo-ui"
import "bitcubo-auth"
import "bitcubo-shell"

// Bit Cubo Lock — entrypoint do bloqueio de sessão (ext-session-lock-v1).
// A UI é o mesmo AuthScreen usado pelo futuro Bit Cubo Greeter; aqui só ficam
// o backend PAM, o WlSessionLock e os dados da sessão (tema/wallpaper/usuário).
ShellRoot {
    id: root

    readonly property string envLight: Quickshell.env("BITCUBO_SHELL_LIGHT") || ""
    readonly property bool darkValue: {
        if (root.envLight === "1")
            return false;
        if (root.envLight === "0")
            return true;
        return Config.theme !== "light";
    }
    readonly property string resolvedLocale: {
        if (Config.language === "pt_BR" || Config.language === "en_US")
            return Config.language;
        var raw = Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "";
        var loc = raw.length > 0 ? raw : Qt.locale().name;
        return loc.toLowerCase().indexOf("pt") === 0 ? "pt_BR" : "en_US";
    }
    readonly property string wallpaperPath: root.darkValue ? Config.wallpaperDark : Config.wallpaperLight

    property string userName: Quickshell.env("USER") || Quickshell.env("LOGNAME") || "user"
    property string displayName: ""
    property string layoutLabel: ""
    property bool capsLockOn: false
    property bool busy: false
    property string errorText: ""
    property int failedAttempts: 0
    property int resetNonce: 0
    property string pendingPassword: ""
    property bool locked: true
    property bool unlockRequested: false
    readonly property string shellCli: Quickshell.env("BITCUBO_SHELL_CLI") || "bitcubo-shell"

    Binding { target: Theme; property: "dark"; value: root.darkValue }
    Binding { target: Theme; property: "reduceMotion"; value: Config.reduceMotion }
    Binding { target: I18n; property: "locale"; value: root.resolvedLocale }

    function notifyShellLockState(active) {
        lockStateProc.command = [root.shellCli, "ipc", "lock-state", active ? "1" : "0"];
        lockStateProc.running = true;
    }

    Process {
        id: lockStateProc
        command: []
        stdout: StdioCollector { onStreamFinished: {} }
        stderr: StdioCollector { onStreamFinished: {} }
    }

    Component.onCompleted: {
        root.locked = true;
        root.notifyShellLockState(true);
        if (!userInfoProc.running)
            userInfoProc.running = true;
    }

    function submitPassword(password) {
        if (root.busy)
            return;
        var pw = String(password || "");
        if (pw.length === 0)
            return;
        root.errorText = "";
        root.busy = true;
        root.pendingPassword = pw;
        if (pam.active)
            pam.abort();
        if (!pam.start()) {
            root.busy = false;
            root.pendingPassword = "";
            root.errorText = I18n.tr("auth.pamError");
            root.resetNonce += 1;
        }
    }

    function unlock() {
        if (root.unlockRequested)
            return;
        root.unlockRequested = true;
        root.busy = false;
        root.errorText = "";
        root.locked = false;
        root.notifyShellLockState(false);
        quitTimer.restart();
    }

    Timer {
        id: quitTimer
        interval: 350
        repeat: false
        onTriggered: Qt.quit()
    }

    Process {
        id: userInfoProc
        command: [
            "sh", "-c",
            "u=\"${USER:-$(id -un)}\"; g=$(getent passwd \"$u\" 2>/dev/null | cut -d: -f5 | cut -d, -f1); printf '%s\\n%s\\n' \"$u\" \"$g\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = String(text || "").split("\n");
                if (lines[0] && lines[0].trim().length > 0)
                    root.userName = lines[0].trim();
                if (lines[1] && lines[1].trim().length > 0)
                    root.displayName = lines[1].trim();
            }
        }
    }

    Process {
        id: layoutProc
        command: ["niri", "msg", "--json", "keyboard-layouts"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var doc = JSON.parse(String(text || "{}"));
                    var names = (doc && Array.isArray(doc.names)) ? doc.names : [];
                    var idx = Number(doc && doc.current_idx !== undefined ? doc.current_idx : 0);
                    if (!isFinite(idx) || idx < 0 || idx >= names.length)
                        idx = 0;
                    if (names.length > 0)
                        root.layoutLabel = String(names[idx] || "");
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 800
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!layoutProc.running)
                layoutProc.running = true;
        }
    }

    Process {
        id: capsProc
        command: [
            "sh", "-c",
            "for f in /sys/class/leds/*capslock*/brightness; do [ -f \"$f\" ] || continue; v=$(cat \"$f\" 2>/dev/null); [ \"$v\" = \"1\" ] && { echo 1; exit 0; }; done; echo 0"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.capsLockOn = String(text || "").trim() === "1"
        }
    }

    Timer {
        interval: 400
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!capsProc.running)
                capsProc.running = true;
        }
    }

    PamContext {
        id: pam
        // Usa o stack de login do sistema (o mesmo do swaylock); não depende
        // de arquivo PAM novo em /etc após upgrades.
        config: "login"
        user: root.userName
        onPamMessage: {
            if (!root.busy)
                return;
            if (responseRequired) {
                var pw = root.pendingPassword;
                root.pendingPassword = "";
                pam.respond(pw);
            }
        }
        onCompleted: function(result) {
            if (result === PamResult.Success) {
                root.unlock();
                return;
            }
            if (!root.busy)
                return;
            root.busy = false;
            root.pendingPassword = "";
            root.failedAttempts += 1;
            root.errorText = result === PamResult.MaxTries
                ? I18n.tr("auth.tooManyAttempts")
                : I18n.tr("auth.wrongPassword", root.failedAttempts);
            root.resetNonce += 1;
        }
        onError: function(error) {
            if (!root.busy)
                return;
            root.busy = false;
            root.pendingPassword = "";
            root.errorText = I18n.tr("auth.pamError");
            root.resetNonce += 1;
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: root.locked

        WlSessionLockSurface {
            id: lockSurface
            color: Theme.dark ? Theme.bgBase : "#ffffff"

            onVisibleChanged: {
                if (visible)
                    Qt.callLater(authScreen.focusInput);
            }

            AuthScreen {
                id: authScreen
                anchors.fill: parent
                mode: "lock"
                wallpaperPath: root.wallpaperPath
                userName: root.userName
                displayName: root.displayName
                cornerLabel: root.layoutLabel
                cornerIcon: "keyboard"
                busy: root.busy
                capsLockOn: root.capsLockOn
                errorText: root.errorText
                failedAttempts: root.failedAttempts
                resetNonce: root.resetNonce
                onSubmitted: function(password) {
                    root.submitPassword(password);
                }
            }
        }
    }
}
