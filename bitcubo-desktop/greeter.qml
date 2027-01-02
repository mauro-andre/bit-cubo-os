import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Greetd
import "bitcubo-ui"
import "bitcubo-auth"

// Bit Cubo Greeter — tela de login própria sobre niri + greetd.
// Reutiliza literalmente o mesmo AuthScreen.qml do Bit Cubo Lock (visual e
// interação idênticos; só o backend muda: greetd no lugar de PAM/session-lock).
ShellRoot {
    id: root

    readonly property string cacheDir: Quickshell.env("BITCUBO_GREETER_CACHE") || "/var/cache/bit-cubo/greeter"
    readonly property string statePath: root.cacheDir + "/state.json"
    readonly property string usersCacheDir: root.cacheDir + "/users"
    readonly property string greeterBin: Quickshell.env("BITCUBO_GREETER_BIN") || "/usr/bin/bitcubo-greeter"
    readonly property string defaultWallpaperDark: "/usr/share/bit-cubo/wallpapers/dark/bit-cubo-dark-wave-center.png"
    readonly property string defaultWallpaperLight: "/usr/share/bit-cubo/wallpapers/light/bit-cubo-light-wave-center.png"

    property var users: []
    property var sessions: []
    property string currentUser: ""
    property string displayName: ""
    property int currentSessionIndex: 0
    property var snapshot: root.defaultSnapshot()
    property var memory: ({})
    property bool usersLoaded: false
    property bool sessionsLoaded: false
    property bool memoryLoaded: false
    property bool initialized: false

    property bool busy: false
    property bool launching: false
    property string errorText: ""
    property int failedAttempts: 0
    property int resetNonce: 0
    property string pendingPassword: ""
    property bool capsLockOn: false

    property bool keyboardApplyRunning: false
    property bool keyboardApplyPending: false

    readonly property string defaultLocale: {
        var raw = Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "";
        if (raw.length === 0)
            raw = String(Qt.locale().name || "");
        return raw.toLowerCase().indexOf("pt") === 0 ? "pt_BR" : "en_US";
    }

    readonly property bool darkValue: root.snapshot.theme !== "light"
    readonly property bool reduceValue: root.snapshot.reduceMotion === true
    readonly property string resolvedLocale: {
        var lang = root.snapshot.language;
        if (lang === "pt_BR" || lang === "en_US")
            return lang;
        return root.defaultLocale;
    }
    readonly property string wallpaperPath: {
        var p = root.darkValue ? root.snapshot.wallpaperDark : root.snapshot.wallpaperLight;
        if (typeof p !== "string" || p.length === 0)
            p = root.darkValue ? root.defaultWallpaperDark : root.defaultWallpaperLight;
        return p;
    }
    readonly property var authUsers: {
        var out = [];
        for (var i = 0; i < root.users.length; i++) {
            var u = root.users[i];
            out.push({ "username": u.username, "name": u.name });
        }
        return out;
    }
    readonly property var sessionNames: {
        var out = [];
        for (var i = 0; i < root.sessions.length; i++)
            out.push(String(root.sessions[i].name || root.sessions[i].id || ""));
        return out;
    }
    readonly property string currentSessionName: {
        var list = root.sessions;
        if (root.currentSessionIndex >= 0 && root.currentSessionIndex < list.length)
            return String(list[root.currentSessionIndex].name || "");
        return "";
    }

    Binding { target: Theme; property: "dark"; value: root.darkValue }
    Binding { target: Theme; property: "reduceMotion"; value: root.reduceValue }
    Binding { target: I18n; property: "locale"; value: root.resolvedLocale }

    function defaultSnapshot() {
        return {
            "username": "",
            "theme": "dark",
            "language": root ? root.defaultLocale : "en_US",
            "reduceMotion": false,
            "wallpaperDark": root ? root.defaultWallpaperDark : "/usr/share/bit-cubo/wallpapers/dark/bit-cubo-dark-wave-center.png",
            "wallpaperLight": root ? root.defaultWallpaperLight : "/usr/share/bit-cubo/wallpapers/light/bit-cubo-light-wave-center.png",
            "keyboardLayout": "",
            "keyboardOptions": ""
        };
    }

    function findUser(username) {
        for (var i = 0; i < root.users.length; i++) {
            if (root.users[i].username === username)
                return root.users[i];
        }
        return null;
    }

    function parseJsonObject(text) {
        try {
            var doc = JSON.parse(String(text || ""));
            if (doc && typeof doc === "object")
                return doc;
        } catch (e) {}
        return {};
    }

    function _splitExec(line) {
        var out = [];
        var cur = "";
        var quote = "";
        var esc = false;
        var s = String(line || "");
        for (var i = 0; i < s.length; i++) {
            var ch = s.charAt(i);
            if (esc) {
                cur += ch;
                esc = false;
                continue;
            }
            if (ch === "\\" && quote !== "'") {
                esc = true;
                continue;
            }
            if (quote.length > 0) {
                if (ch === quote) {
                    quote = "";
                } else {
                    cur += ch;
                }
                continue;
            }
            if (ch === '"' || ch === "'") {
                quote = ch;
                continue;
            }
            if (ch === " " || ch === "\t") {
                if (cur.length > 0) {
                    out.push(cur);
                    cur = "";
                }
                continue;
            }
            cur += ch;
        }
        if (cur.length > 0)
            out.push(cur);
        return out;
    }

    function parseSessionsOutput(output) {
        var lines = String(output || "").split("\n");
        var blocks = [];
        var current = null;
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i];
            if (line.indexOf("FILE:") === 0) {
                if (current)
                    blocks.push(current);
                current = { "path": line.substring(5).trim(), "lines": [] };
            } else if (line.trim() === "END") {
                if (current) {
                    blocks.push(current);
                    current = null;
                }
            } else if (current) {
                current.lines.push(line);
            }
        }
        if (current)
            blocks.push(current);

        var seen = {};
        var list = [];
        for (var b = 0; b < blocks.length; b++) {
            var block = blocks[b];
            var base = String(block.path || "").split("/").pop();
            if (!base || seen[base])
                continue;
            var name = "";
            var exec = "";
            var desktopNames = "";
            var hidden = false;
            var inDesktop = false;
            for (var j = 0; j < block.lines.length; j++) {
                var l = String(block.lines[j] || "").trim();
                if (l.indexOf("[") === 0) {
                    inDesktop = l === "[Desktop Entry]";
                    continue;
                }
                if (!inDesktop)
                    continue;
                if (!name && l.indexOf("Name=") === 0)
                    name = l.substring(5).trim();
                else if (!exec && l.indexOf("Exec=") === 0)
                    exec = l.substring(5).trim();
                else if (!desktopNames && l.indexOf("DesktopNames=") === 0)
                    desktopNames = l.substring(13).trim();
                else if (l === "Hidden=true" || l === "NoDisplay=true")
                    hidden = true;
            }
            if (hidden || !name || !exec)
                continue;
            var argv = root._splitExec(exec);
            if (argv.length === 0)
                continue;
            seen[base] = true;
            list.push({
                "id": base,
                "name": name,
                "exec": exec,
                "argv": argv,
                "desktopNames": desktopNames,
                "path": block.path
            });
        }
        list.sort(function(a, b) { return String(a.name).localeCompare(String(b.name)); });
        return list;
    }

    function sessionEnv(session) {
        var env = ["XDG_SESSION_TYPE=wayland"];
        var desktopId = String(session.id || "").replace(/\.desktop$/, "");
        if (desktopId.length > 0) {
            env.push("XDG_SESSION_DESKTOP=" + desktopId);
            env.push("DESKTOP_SESSION=" + desktopId);
        }
        var names = String(session.desktopNames || "").replace(/;/g, ":").replace(/^:+|:+$/g, "");
        if (names.length > 0)
            env.push("XDG_CURRENT_DESKTOP=" + names);
        return env;
    }

    function chooseSessionFor(username) {
        var saved = (root.memory && root.memory.userSessions && username)
            ? String(root.memory.userSessions[username] || "")
            : "";
        if (!saved && root.memory && root.memory.lastSessionId)
            saved = String(root.memory.lastSessionId || "");
        var list = root.sessions;
        if (saved.length > 0) {
            for (var i = 0; i < list.length; i++) {
                if (String(list[i].id || "") === saved)
                    return i;
            }
        }
        for (var j = 0; j < list.length; j++) {
            if (String(list[j].id || "") === "niri.desktop")
                return j;
        }
        return list.length > 0 ? 0 : -1;
    }

    function maybeInitialize() {
        if (root.initialized || !root.usersLoaded || !root.sessionsLoaded || !root.memoryLoaded)
            return;
        root.initialized = true;
        var wanted = root.memory && typeof root.memory.lastUser === "string"
            ? root.memory.lastUser
            : "";
        if (!root.findUser(wanted))
            wanted = root.users.length > 0 ? root.users[0].username : "";
        root.currentSessionIndex = root.chooseSessionFor(wanted);
        if (wanted.length > 0)
            root.loadUser(wanted);
    }

    function loadUser(username) {
        var user = root.findUser(username);
        root.currentUser = username;
        root.displayName = user ? String(user.name || user.username) : username;
        root.failedAttempts = 0;
        root.errorText = "";
        root.resetNonce += 1;
        root.snapshot = root.defaultSnapshot();
        if (username.length > 0) {
            snapshotFile.path = root.usersCacheDir + "/" + username + "/theme.json";
        } else {
            snapshotFile.path = "";
        }
    }

    function selectUser(username) {
        if (root.busy || root.launching)
            return;
        var user = root.findUser(username);
        if (!user)
            return;
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
        root.currentSessionIndex = root.chooseSessionFor(username);
        root.loadUser(username);
    }

    function selectSession(index) {
        if (root.busy || root.launching)
            return;
        if (index < 0 || index >= root.sessions.length)
            return;
        root.currentSessionIndex = index;
    }

    function applySnapshot(text, username) {
        if (!username || username !== root.currentUser)
            return;
        var doc = root.parseJsonObject(text);
        if (doc.username && String(doc.username) !== username)
            return;
        var theme = doc.theme === "light" ? "light" : "dark";
        var lang = (doc.language === "pt_BR" || doc.language === "en_US")
            ? doc.language
            : root.defaultLocale;
        var wd = typeof doc.wallpaperDark === "string" && doc.wallpaperDark.length > 0
            ? doc.wallpaperDark
            : root.defaultWallpaperDark;
        var wl = typeof doc.wallpaperLight === "string" && doc.wallpaperLight.length > 0
            ? doc.wallpaperLight
            : root.defaultWallpaperLight;
        root.snapshot = {
            "username": username,
            "theme": theme,
            "language": lang,
            "reduceMotion": doc.reduceMotion === true,
            "wallpaperDark": wd,
            "wallpaperLight": wl,
            "keyboardLayout": String(doc.keyboardLayout || ""),
            "keyboardOptions": String(doc.keyboardOptions || "")
        };
        root.applyKeyboardForUser(username);
    }

    function applyKeyboardForUser(username) {
        if (!username || username !== root.currentUser)
            return;
        if (root.keyboardApplyRunning) {
            root.keyboardApplyPending = true;
            return;
        }
        root.keyboardApplyRunning = true;
        root.keyboardApplyPending = false;
        keyboardProc.command = [root.greeterBin, "apply-keyboard", username];
        keyboardProc.running = true;
    }

    function submitPassword(password) {
        if (root.busy || root.launching)
            return;
        var pw = String(password || "");
        if (pw.length === 0)
            return;
        if (!root.initialized || root.currentUser.length === 0) {
            root.errorText = I18n.tr("auth.greetdUnavailable");
            root.resetNonce += 1;
            return;
        }
        if (!Greetd.available) {
            root.errorText = I18n.tr("auth.greetdUnavailable");
            root.resetNonce += 1;
            return;
        }
        root.errorText = "";
        root.busy = true;
        root.launching = false;
        root.pendingPassword = pw;
        root.resetNonce += 1;
        authTimeout.restart();
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
        Greetd.createSession(root.currentUser);
    }

    function failAuthError(wasLaunching, message) {
        root.busy = false;
        root.launching = false;
        root.pendingPassword = "";
        authTimeout.stop();
        launchTimeout.stop();
        root.errorText = wasLaunching
            ? I18n.tr("auth.sessionFailed")
            : (String(message || "").length > 0 ? String(message) : I18n.tr("auth.pamError"));
        root.resetNonce += 1;
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
    }

    function looksLikeLockout(message) {
        return /too many|maximum|locked|lockout/i.test(String(message || ""));
    }

    function saveMemoryAndLaunch() {
        if (root.currentSessionIndex < 0 || root.currentSessionIndex >= root.sessions.length) {
            root.failAuthError(true, "");
            return;
        }
        var session = root.sessions[root.currentSessionIndex];
        var next = {
            "lastUser": root.currentUser,
            "lastSessionId": String(session.id || ""),
            "userSessions": {}
        };
        var oldSessions = (root.memory && root.memory.userSessions && typeof root.memory.userSessions === "object")
            ? root.memory.userSessions : {};
        for (var k in oldSessions)
            next.userSessions[k] = oldSessions[k];
        if (root.currentUser.length > 0)
            next.userSessions[root.currentUser] = String(session.id || "");
        root.memory = next;
        var json = JSON.stringify(next);
        stateSaveProc.pendingSession = session;
        stateSaveProc.command = [
            "sh", "-c",
            "umask 077; mkdir -p \"$1\" 2>/dev/null || true; "
                + "printf '%s' \"$2\" > \"$1/state.json.tmp\" 2>/dev/null && "
                + "mv -f \"$1/state.json.tmp\" \"$1/state.json\" 2>/dev/null; exit 0",
            "sh", root.cacheDir, json
        ];
        stateSaveProc.running = true;
    }

    function startSession(session) {
        if (!session || Greetd.state !== GreetdState.ReadyToLaunch) {
            root.failAuthError(true, "");
            return;
        }
        var args = (session.argv && session.argv.length > 0)
            ? session.argv
            : String(session.exec || "niri-session").trim().split(/\s+/);
        launchTimeout.restart();
        Greetd.launch(args, root.sessionEnv(session), true);
    }

    Component.onCompleted: {
        if (!Greetd.available)
            root.errorText = I18n.tr("auth.greetdUnavailable");
    }

    // ── Lista de usuários humanos ───────────────────────────────────────
    property Process usersProc: Process {
        id: usersProc
        running: true
        command: [
            "sh", "-c",
            "getent passwd | awk -F: '(($3>=1000 && $3<60000) || ($3>=60001 && $3<=60513)) && $1!=\"nobody\" && $7!~/(nologin|false)$/ && $6!=\"/var/empty\" {print $1\":\"$3\":\"$5\":\"$6\":\"$7}'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = String(text || "").split("\n");
                var list = [];
                for (var i = 0; i < lines.length; i++) {
                    var line = lines[i].trim();
                    if (line.length === 0)
                        continue;
                    var parts = line.split(":");
                    if (parts.length < 5)
                        continue;
                    var gecos = String(parts[2] || "").split(",")[0].trim();
                    list.push({
                        "username": parts[0],
                        "name": gecos.length > 0 ? gecos : parts[0]
                    });
                }
                list.sort(function(a, b) { return String(a.username).localeCompare(String(b.username)); });
                root.users = list;
                root.usersLoaded = true;
                root.maybeInitialize();
            }
        }
    }

    // ── Memória: último usuário/sessão ──────────────────────────────────
    property FileView stateFile: FileView {
        id: stateFile
        path: root.statePath
        printErrors: false
        onLoaded: {
            root.memory = root.parseJsonObject(stateFile.text());
            root.memoryLoaded = true;
            root.maybeInitialize();
        }
        onLoadFailed: function(error) {
            root.memory = {};
            root.memoryLoaded = true;
            root.maybeInitialize();
        }
    }

    // ── Sessões Wayland disponíveis ─────────────────────────────────────
    property Process sessionsProc: Process {
        id: sessionsProc
        running: true
        command: [
            "sh", "-c",
            "for f in /usr/local/share/wayland-sessions/*.desktop /usr/share/wayland-sessions/*.desktop; do "
                + "[ -f \"$f\" ] || continue; printf 'FILE:%s\\n' \"$f\"; cat \"$f\"; printf '\\nEND\\n'; done"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var list = root.parseSessionsOutput(text);
                if (list.length === 0) {
                    list = [{
                        "id": "niri.desktop",
                        "name": "Niri",
                        "exec": "niri-session",
                        "argv": ["niri-session"],
                        "desktopNames": "niri",
                        "path": "/usr/share/wayland-sessions/niri.desktop"
                    }];
                }
                root.sessions = list;
                root.sessionsLoaded = true;
                root.maybeInitialize();
            }
        }
    }

    // ── Snapshot de tema/wallpaper/idioma/teclado do usuário ────────────
    property FileView snapshotFile: FileView {
        id: snapshotFile
        path: ""
        printErrors: false
        onLoaded: {
            var expected = root.usersCacheDir + "/" + root.currentUser + "/theme.json";
            if (snapshotFile.path === expected)
                root.applySnapshot(snapshotFile.text(), root.currentUser);
        }
        onLoadFailed: function(error) {
            var expected = root.usersCacheDir + "/" + root.currentUser + "/theme.json";
            if (snapshotFile.path === expected)
                root.applySnapshot("", root.currentUser);
        }
    }

    property Process keyboardProc: Process {
        id: keyboardProc
        running: false
        onExited: function(exitCode) {
            root.keyboardApplyRunning = false;
            if (root.keyboardApplyPending) {
                root.keyboardApplyPending = false;
                root.applyKeyboardForUser(root.currentUser);
            }
        }
    }

    // ── Gravação atômica do estado antes de iniciar a sessão ────────────
    property Process stateSaveProc: Process {
        id: stateSaveProc
        property var pendingSession: null
        running: false
        onExited: function(exitCode) {
            var session = stateSaveProc.pendingSession;
            stateSaveProc.pendingSession = null;
            if (session)
                root.startSession(session);
        }
    }

    // ── Layout de teclado / Caps Lock ───────────────────────────────────
    property Process capsProc: Process {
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

    Timer {
        id: authTimeout
        interval: 15000
        repeat: false
        onTriggered: {
            if (!root.busy || root.launching)
                return;
            root.failAuthError(false, "");
        }
    }

    Timer {
        id: launchTimeout
        interval: 15000
        repeat: false
        onTriggered: {
            if (!root.launching)
                return;
            root.failAuthError(true, "");
        }
    }

    // ── Backend greetd ──────────────────────────────────────────────────
    Connections {
        target: Greetd
        enabled: true

        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (Greetd.state === GreetdState.Inactive)
                return;
            if (responseRequired) {
                var pw = root.pendingPassword;
                root.pendingPassword = "";
                Greetd.respond(pw);
                return;
            }
            if (error && String(message || "").trim().length > 0 && !root.launching)
                root.errorText = String(message).trim();
        }

        function onReadyToLaunch() {
            authTimeout.stop();
            root.pendingPassword = "";
            root.failedAttempts = 0;
            root.errorText = "";
            root.busy = true;
            root.launching = true;
            root.saveMemoryAndLaunch();
        }

        function onAuthFailure(message) {
            var wasLaunching = root.launching;
            root.failedAttempts += 1;
            var lockout = root.looksLikeLockout(message);
            root.busy = false;
            root.launching = false;
            root.pendingPassword = "";
            authTimeout.stop();
            launchTimeout.stop();
            root.errorText = wasLaunching
                ? I18n.tr("auth.sessionFailed")
                : (lockout
                    ? I18n.tr("auth.tooManyAttempts")
                    : I18n.tr("auth.wrongPassword", root.failedAttempts));
            root.resetNonce += 1;
            if (Greetd.state !== GreetdState.Inactive)
                Greetd.cancelSession();
        }

        function onError(error) {
            var wasLaunching = root.launching;
            root.failAuthError(wasLaunching, "");
        }

        function onLaunched() {
            root.launching = false;
        }

        function onStateChanged() {
            if (Greetd.state === GreetdState.Inactive) {
                root.pendingPassword = "";
                if (root.busy && !root.launching)
                    authTimeout.stop();
            }
        }
    }

    // ── Superfícies em todas as saídas ──────────────────────────────────
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: greeterSurface
            required property var modelData
            screen: modelData
            anchors { top: true; left: true; right: true; bottom: true }
            margins { top: 0; left: 0; right: 0; bottom: 0 }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "bitcubo-greeter"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: Theme.dark ? Theme.bgBase : "#ffffff"

            AuthScreen {
                id: authScreen
                anchors.fill: parent
                mode: "greeter"
                wallpaperPath: root.wallpaperPath
                userName: root.currentUser
                displayName: root.displayName
                cornerLabel: root.currentSessionName
                cornerIcon: "display"
                busy: root.busy
                capsLockOn: root.capsLockOn
                errorText: root.errorText
                failedAttempts: root.failedAttempts
                resetNonce: root.resetNonce
                inputEnabled: !root.launching
                userOptions: root.authUsers
                sessionOptions: root.sessionNames
                sessionIndex: root.currentSessionIndex
                onSubmitted: function(password) {
                    root.submitPassword(password);
                }
                onUserSelected: function(username) {
                    root.selectUser(username);
                }
                onSessionSelected: function(index) {
                    root.selectSession(index);
                }
            }
        }
    }
}
