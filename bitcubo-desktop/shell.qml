import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "bitcubo-ui"
import "bitcubo-shell"

// Bit Cubo Shell — Fase 2/3: barra/abas/tema/vidro + config persistente, i18n,
// launcher e IPC local. Tema/idioma/reduceMotion vêm de Config (settings.json)
// e podem ser alterados ao vivo via `bitcubo-shell` (watchChanges) ou IPC.
ShellRoot {
    id: root

    readonly property string envLight: Quickshell.env("BITCUBO_SHELL_LIGHT") || ""
    readonly property string envReduce: Quickshell.env("BITCUBO_SHELL_REDUCE_MOTION") || ""
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000"
    readonly property string shellCli: Quickshell.env("BITCUBO_SHELL_CLI") || "bitcubo-shell"
    property bool themeSyncPending: false
    property bool blurSyncPending: false
    property bool idleLockCooldown: false
    property bool sessionLocked: false
    property bool displayPoweredOff: false
    property bool suspendTriggered: false

    readonly property string powerSource: SystemStatus.onBattery ? "battery" : "ac"
    readonly property var powerCfg: {
        Config.powerData;
        return Config.powerSection(root.powerSource);
    }
    readonly property int powerLockSeconds: Number(root.powerCfg.lockSeconds) || 0
    readonly property int powerDisplayOffSeconds: Number(root.powerCfg.displayOffSeconds) || 0
    readonly property int powerPostLockDisplayOffSeconds: Number(root.powerCfg.displayOffAfterLockSeconds) || 0
    readonly property int powerSuspendSeconds: Number(root.powerCfg.suspendSeconds) || 0

    readonly property bool darkValue: {
        if (root.envLight === "1")
            return false;
        if (root.envLight === "0")
            return true;
        return Config.theme !== "light";
    }

    readonly property bool reduceValue: {
        if (root.envReduce === "1")
            return true;
        if (root.envReduce === "0")
            return false;
        return Config.reduceMotion;
    }

    readonly property string resolvedLocale: {
        if (Config.language === "pt_BR" || Config.language === "en_US")
            return Config.language;
        var raw = Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "";
        var loc = raw.length > 0 ? raw : Qt.locale().name;
        return loc.toLowerCase().indexOf("pt") === 0 ? "pt_BR" : "en_US";
    }

    // Tela atualmente focada (para overlays únicos: launcher, settings, OSD etc.);
    // barras e wallpaper são instanciados por saída via Variants(Quickshell.screens).
    readonly property var focusedScreen: {
        var list = Quickshell.screens || [];
        var name = String(niriService ? (niriService.focusedOutput || "") : "");
        for (var i = 0; i < list.length; i++) {
            if (String(list[i].name || "") === name)
                return list[i];
        }
        return list.length > 0 ? list[0] : null;
    }

    Binding { target: Theme; property: "dark"; value: root.darkValue }
    Binding { target: Theme; property: "reduceMotion"; value: root.reduceValue }
    Binding { target: I18n; property: "locale"; value: root.resolvedLocale }

    Component.onCompleted: {
        var scale = Number(Quickshell.env("BITCUBO_MOTION_SCALE"));
        Theme.motionScale = (isFinite(scale) && scale > 0) ? scale : 1.0;
    }

    function applySystemTheme() {
        if (themeSyncProc.running) {
            root.themeSyncPending = true;
            return;
        }
        themeSyncProc.value = Config.theme;
        themeSyncProc.opacity = String(Config.terminalOpacity);
        themeSyncProc.running = true;
    }

    function applyBlur() {
        if (blurSyncProc.running) {
            root.blurSyncPending = true;
            return;
        }
        blurSyncProc.value = String(Config.blurStrength);
        blurSyncProc.running = true;
    }

    Connections {
        target: Config
        function onLoadedChanged() {
            if (!Config.loaded)
                return;
            root.applySystemTheme();
            root.applyBlur();
        }
        function onThemeChanged() {
            if (Config.loaded)
                themeSyncDebounce.restart();
        }
        function onBlurStrengthChanged() {
            if (Config.loaded)
                blurSyncDebounce.restart();
        }
        function onTerminalOpacityChanged() {
            if (Config.loaded)
                themeSyncDebounce.restart();
        }
        function onWallpaperDarkChanged() {
            if (Config.loaded)
                themeSyncDebounce.restart();
        }
        function onWallpaperLightChanged() {
            if (Config.loaded)
                themeSyncDebounce.restart();
        }
        function onLanguageChanged() {
            if (Config.loaded)
                themeSyncDebounce.restart();
        }
        function onReduceMotionChanged() {
            if (Config.loaded)
                themeSyncDebounce.restart();
        }
    }

    Timer {
        id: blurSyncDebounce
        interval: 160
        repeat: false
        onTriggered: root.applyBlur()
    }

    Timer {
        id: themeSyncDebounce
        interval: 160
        repeat: false
        onTriggered: root.applySystemTheme()
    }

    Process {
        id: themeSyncProc
        property string value: ""
        property string opacity: ""
        command: [
            "sh", "-c",
            "cli=\"$1\"; if [ ! -x \"$cli\" ]; then cli=$(command -v \"$cli\" 2>/dev/null || true); fi; if [ -n \"$cli\" ] && [ -x \"$cli\" ]; then \"$cli\" \"$2\" \"$3\" \"$4\"; fi",
            "sh", root.shellCli, "sync-theme", value, opacity
        ]
        stdout: StdioCollector { onStreamFinished: {} }
        onExited: function(exitCode) {
            if (root.themeSyncPending) {
                root.themeSyncPending = false;
                root.applySystemTheme();
            }
        }
    }

    Process {
        id: blurSyncProc
        property string value: ""
        command: [
            "sh", "-c",
            "cli=\"$1\"; if [ ! -x \"$cli\" ]; then cli=$(command -v \"$cli\" 2>/dev/null || true); fi; if [ -n \"$cli\" ] && [ -x \"$cli\" ]; then \"$cli\" \"$2\" \"$3\"; fi",
            "sh", root.shellCli, "sync-blur", value
        ]
        stdout: StdioCollector { onStreamFinished: {} }
        onExited: function(exitCode) {
            if (root.blurSyncPending) {
                root.blurSyncPending = false;
                root.applyBlur();
            }
        }
    }

    function handleIpc(line) {
        var raw = String(line || "").trim();
        if (raw.length === 0)
            return;
        var parts = raw.split(/\s+/);
        var verb = parts[0];
        var arg = parts.length > 1 ? parts[1] : "";
        if (verb === "launcher") {
            if (arg === "open") {
                notificationCenter.close();
                controlCenter.close();
                settings.close();
                sessionMenu.close();
                clipboard.close();
                launcher.open();
            } else if (arg === "close") {
                launcher.close();
            } else {
                notificationCenter.close();
                controlCenter.close();
                settings.close();
                sessionMenu.close();
                clipboard.close();
                launcher.toggle();
            }
        } else if (verb === "clipboard") {
            if (arg === "open") {
                launcher.close();
                notificationCenter.close();
                controlCenter.close();
                settings.close();
                sessionMenu.close();
                clipboard.open();
            } else if (arg === "close") {
                clipboard.close();
            } else {
                launcher.close();
                notificationCenter.close();
                controlCenter.close();
                settings.close();
                sessionMenu.close();
                clipboard.toggle();
            }
        } else if (verb === "theme") {
            if (arg === "dark" || arg === "light")
                Config.setTheme(arg);
            else
                Config.toggleTheme();
        } else if (verb === "language") {
            if (arg === "auto" || arg === "en_US" || arg === "pt_BR")
                Config.setLanguage(arg);
        } else if (verb === "notifications") {
            if (arg === "open") {
                controlCenter.close();
                settings.close();
                sessionMenu.close();
                clipboard.close();
                notificationCenter.open();
            } else if (arg === "close") {
                notificationCenter.close();
            } else {
                controlCenter.close();
                settings.close();
                sessionMenu.close();
                clipboard.close();
                notificationCenter.toggle();
            }
        } else if (verb === "control-center" || verb === "controlcenter") {
            if (arg === "open") {
                notificationCenter.close();
                settings.close();
                sessionMenu.close();
                clipboard.close();
                controlCenter.open();
            } else if (arg === "close") {
                controlCenter.close();
            } else {
                notificationCenter.close();
                settings.close();
                sessionMenu.close();
                clipboard.close();
                controlCenter.toggle();
            }
        } else if (verb === "settings") {
            var page = parts.length > 2 ? String(parts[2] || "") : "";
            if (arg === "open") {
                launcher.close();
                notificationCenter.close();
                controlCenter.close();
                sessionMenu.close();
                clipboard.close();
                settings.open(page);
            } else if (arg === "close") {
                settings.close();
            } else {
                launcher.close();
                notificationCenter.close();
                controlCenter.close();
                sessionMenu.close();
                clipboard.close();
                settings.toggle();
            }
        } else if (verb === "session-menu" || verb === "powermenu") {
            if (arg === "open") {
                launcher.close();
                notificationCenter.close();
                controlCenter.close();
                settings.close();
                clipboard.close();
                sessionMenu.open();
            } else if (arg === "close") {
                sessionMenu.close();
            } else {
                launcher.close();
                notificationCenter.close();
                controlCenter.close();
                settings.close();
                clipboard.close();
                sessionMenu.toggle();
            }
        } else if (verb === "osd") {
            if (arg === "volume")
                osd.showVolume(Number(parts[2] || 0), String(parts[3] || "0") === "1");
            else if (arg === "brightness")
                osd.showBrightness(Number(parts[2] || 0));
            else if (arg === "kbd-brightness")
                osd.showKbdBrightness(Number(parts[2] || 0));
            else if (arg === "mic")
                osd.showMic(String(parts[2] || "0") === "1");
            else if (arg === "color")
                osd.showColor(String(parts[2] || ""));
            else if (arg === "hide")
                osd.hide();
        } else if (verb === "dnd") {
            if (arg === "on")
                Config.setDnd(true);
            else if (arg === "off")
                Config.setDnd(false);
            else
                Config.toggleDnd();
        } else if (verb === "keep-awake" || verb === "keepawake" || verb === "idle-inhibit") {
            if (arg === "off") {
                SystemStatus.setKeepAwake(false, 0);
            } else if (arg === "on") {
                var mins = parts.length > 2 ? Number(parts[2]) : 0;
                if (!isFinite(mins) || mins < 0)
                    mins = 0;
                SystemStatus.setKeepAwake(true, mins);
            } else if (arg === "timer") {
                var tmins = parts.length > 2 ? Number(parts[2]) : 0;
                if (isFinite(tmins) && tmins > 0)
                    SystemStatus.setKeepAwake(true, tmins);
            } else {
                SystemStatus.toggleKeepAwake();
            }
        } else if (verb === "lock-state") {
            if (arg === "1") {
                root.sessionLocked = true;
                if (root.powerPostLockDisplayOffSeconds > 0 && !SystemStatus.keepAwake) {
                    postLockDisplayTimer.interval = root.powerPostLockDisplayOffSeconds * 1000;
                    postLockDisplayTimer.restart();
                }
            } else {
                root.sessionLocked = false;
                postLockDisplayTimer.stop();
                root.powerOnDisplays();
            }
        }
    }

    function powerOffDisplays() {
        if (root.displayPoweredOff)
            return;
        root.displayPoweredOff = true;
        Quickshell.execDetached(["niri", "msg", "action", "power-off-monitors"]);
    }

    function powerOnDisplays() {
        if (!root.displayPoweredOff)
            return;
        root.displayPoweredOff = false;
        Quickshell.execDetached(["niri", "msg", "action", "power-on-monitors"]);
    }

    function requestSuspend() {
        if (root.suspendTriggered)
            return;
        root.suspendTriggered = true;
        Quickshell.execDetached([root.shellCli, "session", "suspend"]);
    }

    Connections {
        target: SystemStatus
        function onKeepAwakeFeedback(enabled, minutes) {
            osd.showKeepAwake(enabled, minutes);
        }
    }

    // IPC local simples (linhas de texto): `bitcubo-shell ipc launcher toggle`
    SocketServer {
        id: ipcServer
        active: true
        path: root.runtimeDir + "/bitcubo-shell.sock"
        handler: Component {
            Socket {
                parser: SplitParser {
                    onRead: function(line) {
                        root.handleIpc(line);
                    }
                }
            }
        }
    }

    Niri {
        id: niriService
        reservedTop: Theme.barHeight
        wideColumnPercent: Config.wideColumnPercent
        defaultColumnPercent: Theme.defaultColumnPercent
    }

    // Wallpaper em cada saída.
    Variants {
        model: Quickshell.screens
        Background {
            required property var modelData
            screen: modelData
        }
    }

    // Uma barra por saída, cada uma com o workspace/abas daquele monitor.
    Variants {
        model: Quickshell.screens
        Bar {
            required property var modelData
            screen: modelData
            outputName: String(modelData.name || "")
            niri: niriService
            onLauncherRequested: {
                notificationCenter.close();
                controlCenter.close();
                settings.close();
                sessionMenu.close();
                launcher.toggle();
            }
            onNotificationsRequested: {
                controlCenter.close();
                settings.close();
                sessionMenu.close();
                notificationCenter.toggle();
            }
            onControlCenterRequested: {
                notificationCenter.close();
                settings.close();
                sessionMenu.close();
                controlCenter.toggle();
            }
        }
    }

    // Energia por inatividade (ext-idle-notify-v1 via niri): bloqueio,
    // desligar telas e suspender, com tempos separados para AC e bateria.
    // O Manter acordado pausa todos; ao desligar, os monitores recomeçam cheios.
    IdleMonitor {
        id: idleLockMonitor
        enabled: Config.loaded && root.powerLockSeconds > 0
            && !SystemStatus.keepAwake && !idleLockProc.running && !root.idleLockCooldown
        timeout: Math.max(1, root.powerLockSeconds)
        respectInhibitors: true
        onIsIdleChanged: {
            if (!isIdle || !enabled)
                return;
            if (idleLockProc.running || root.idleLockCooldown)
                return;
            // Guarda imediata contra dois disparos antes de Process.running propagar.
            root.idleLockCooldown = true;
            idleLockProc.running = true;
        }
    }

    IdleMonitor {
        id: idleDisplayMonitor
        enabled: Config.loaded && root.powerDisplayOffSeconds > 0
            && !SystemStatus.keepAwake && !root.displayPoweredOff
        timeout: Math.max(1, root.powerDisplayOffSeconds)
        respectInhibitors: true
        onIsIdleChanged: {
            if (!isIdle || !enabled)
                return;
            root.powerOffDisplays();
        }
    }

    // Enquanto as telas estão em DPMS off, detecta a primeira atividade para
    // religá-las (o IdleMonitor de timeout normal fica desabilitado nesse estado).
    IdleMonitor {
        id: wakeDisplayMonitor
        timeout: 1
        respectInhibitors: false
        enabled: root.displayPoweredOff
        onIsIdleChanged: {
            if (!enabled || isIdle)
                return;
            root.powerOnDisplays();
        }
    }

    IdleMonitor {
        id: idleSuspendMonitor
        enabled: Config.loaded && root.powerSuspendSeconds > 0 && !SystemStatus.keepAwake
        timeout: Math.max(1, root.powerSuspendSeconds)
        respectInhibitors: true
        onIsIdleChanged: {
            if (!enabled)
                return;
            if (!isIdle) {
                root.suspendTriggered = false;
                return;
            }
            root.requestSuspend();
        }
    }

    Timer {
        id: postLockDisplayTimer
        repeat: false
        running: false
        onTriggered: root.powerOffDisplays()
    }

    Process {
        id: idleLockProc
        running: false
        command: [
            "sh", "-c",
            "if pgrep -x swaylock >/dev/null 2>&1; then while pgrep -x swaylock >/dev/null 2>&1; do sleep 1; done; exit 0; fi; cli=\"$1\"; if [ ! -x \"$cli\" ]; then cli=$(command -v \"$cli\" 2>/dev/null || true); fi; if [ -n \"$cli\" ] && [ -x \"$cli\" ]; then exec \"$cli\" session lock; fi; exit 1",
            "sh", root.shellCli
        ]
        stdout: StdioCollector { onStreamFinished: {} }
        onExited: function(exitCode) {
            root.idleLockCooldown = true;
            idleLockRearmTimer.restart();
        }
    }

    Timer {
        id: idleLockRearmTimer
        interval: 1200
        repeat: false
        onTriggered: root.idleLockCooldown = false
    }

    Launcher {
        id: launcher
        screen: root.focusedScreen
    }

    Clipboard {
        id: clipboard
        screen: root.focusedScreen
    }

    NotificationCenter {
        id: notificationCenter
        screen: root.focusedScreen
    }

    ControlCenter {
        id: controlCenter
        screen: root.focusedScreen
        onSettingsRequested: {
            controlCenter.close();
            sessionMenu.close();
            settings.open();
        }
        onUpdatesRequested: {
            controlCenter.close();
            sessionMenu.close();
            settings.open("updates");
        }
        onSessionMenuRequested: {
            launcher.close();
            notificationCenter.close();
            settings.close();
            sessionMenu.open();
        }
    }

    Settings {
        id: settings
        niri: niriService
        screen: root.focusedScreen
    }

    SessionMenu {
        id: sessionMenu
        screen: root.focusedScreen
    }

    Osd {
        id: osd
        screen: root.focusedScreen
    }

    NotificationToasts {
        screen: root.focusedScreen
    }
}
