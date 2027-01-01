pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Configuração persistente do Bit Cubo Shell (schema v1).
// Fonte de verdade: ~/.config/bit-cubo/shell/settings.json
// Defaults do sistema: /usr/share/bit-cubo/shell/defaults.json
// `bitcubo-shell ensure` faz seed/migração com backup; o shell só lê e grava
// alterações feitas na UI (drag de pins, etc.). Mudanças externas no arquivo
// (ex.: `bitcubo-shell theme light`) são recarregadas ao vivo via watchChanges.
QtObject {
    id: root

    readonly property int schemaVersion: 1
    readonly property int wideColumnPercentMin: 55
    readonly property int wideColumnPercentMax: 90
    readonly property int defaultWideColumnPercent: 65
    readonly property int blurStrengthMin: 16
    readonly property int blurStrengthMax: 160
    readonly property int defaultBlurStrength: 56
    readonly property int terminalOpacityMin: 50
    readonly property int terminalOpacityMax: 100
    readonly property int defaultTerminalOpacity: 85
    readonly property int idleLockMin: 0
    readonly property int idleLockMax: 1440
    readonly property int defaultIdleLockMinutes: 15

    readonly property string homeDir: Quickshell.env("HOME") || "/home"
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (root.homeDir + "/.config")) + "/bit-cubo/shell"
    readonly property string configPath: root.configDir + "/settings.json"
    readonly property string systemDefaultsPath: "/usr/share/bit-cubo/shell/defaults.json"

    property var systemDefaults: ({})
    property var data: root.normalize(root.builtinDefaults())
    property bool loaded: false
    property bool writeBlocked: false
    property string errorText: ""
    property bool _saving: false

    readonly property string theme: root.data.theme === "light" ? "light" : "dark"
    readonly property string language: {
        var v = root.data.language;
        return (v === "en_US" || v === "pt_BR" || v === "auto") ? v : "auto";
    }
    readonly property bool reduceMotion: root.data.reduceMotion === true
    readonly property bool showWebApps: !(root.data.launcher && root.data.launcher.showWebApps === false)
    readonly property bool dnd: (root.data.notifications && root.data.notifications.dnd === true)
    readonly property var pinIds: (root.data && root.data.bar && Array.isArray(root.data.bar.pins)) ? root.data.bar.pins : []
    readonly property int wideColumnPercent: {
        var v = root.data && root.data.bar ? Number(root.data.bar.wideColumnPercent) : root.defaultWideColumnPercent;
        if (!isFinite(v))
            v = root.defaultWideColumnPercent;
        return Math.max(root.wideColumnPercentMin, Math.min(root.wideColumnPercentMax, Math.round(v)));
    }
    readonly property int blurStrength: {
        var a = root.data && root.data.appearance ? root.data.appearance : null;
        var v = a ? Number(a.blurStrength) : root.defaultBlurStrength;
        if (!isFinite(v))
            v = root.defaultBlurStrength;
        return Math.max(root.blurStrengthMin, Math.min(root.blurStrengthMax, Math.round(v)));
    }
    readonly property int terminalOpacity: {
        var t = root.data && root.data.terminal ? root.data.terminal : null;
        var v = t ? Number(t.opacity) : root.defaultTerminalOpacity;
        if (!isFinite(v))
            v = root.defaultTerminalOpacity;
        return Math.max(root.terminalOpacityMin, Math.min(root.terminalOpacityMax, Math.round(v)));
    }
    readonly property int idleLockMinutes: {
        var se = root.data && root.data.session ? root.data.session : null;
        var v = se ? Number(se.idleLockMinutes) : root.defaultIdleLockMinutes;
        if (!isFinite(v))
            v = root.defaultIdleLockMinutes;
        return Math.max(root.idleLockMin, Math.min(root.idleLockMax, Math.round(v)));
    }

    Component.onCompleted: root.bootstrap()

    function clone(value) {
        return JSON.parse(JSON.stringify(value));
    }

    function builtinDefaults() {
        return {
            "configVersion": root.schemaVersion,
            "theme": "dark",
            "language": "auto",
            "reduceMotion": false,
            "appearance": {
                "blurStrength": root.defaultBlurStrength
            },
            "launcher": {
                "showWebApps": true
            },
            "terminal": {
                "opacity": root.defaultTerminalOpacity
            },
            "bar": {
                "pins": ["dev.duxlabs.files", "kitty", "bitcubo-web"],
                "wideColumnPercent": root.defaultWideColumnPercent
            },
            "notifications": {
                "dnd": false
            },
            "session": {
                "idleLockMinutes": root.defaultIdleLockMinutes
            }
        };
    }

    function validPins(value) {
        if (!Array.isArray(value))
            return null;
        var out = [];
        for (var i = 0; i < value.length; i++) {
            var id = String(value[i] || "").trim();
            if (id.length > 0 && out.indexOf(id) === -1)
                out.push(id);
        }
        return out;
    }

    function normalize(raw) {
        var base = root.builtinDefaults();
        var sys = root.systemDefaults && typeof root.systemDefaults === "object" ? root.systemDefaults : {};
        var src = raw && typeof raw === "object" ? raw : {};
        var out = {
            "configVersion": root.schemaVersion,
            "theme": src.theme !== undefined ? src.theme : (sys.theme !== undefined ? sys.theme : base.theme),
            "language": src.language !== undefined ? src.language : (sys.language !== undefined ? sys.language : base.language),
            "reduceMotion": src.reduceMotion !== undefined ? src.reduceMotion : (sys.reduceMotion !== undefined ? sys.reduceMotion : base.reduceMotion),
            "appearance": {
                "blurStrength": root.defaultBlurStrength
            },
            "launcher": {
                "showWebApps": true
            },
            "terminal": {
                "opacity": root.defaultTerminalOpacity
            },
            "bar": {
                "pins": null,
                "wideColumnPercent": root.defaultWideColumnPercent
            },
            "notifications": {
                "dnd": false
            },
            "session": {
                "idleLockMinutes": root.defaultIdleLockMinutes
            }
        };
        if (out.theme !== "dark" && out.theme !== "light")
            out.theme = base.theme;
        if (out.language !== "auto" && out.language !== "en_US" && out.language !== "pt_BR")
            out.language = base.language;
        out.reduceMotion = out.reduceMotion === true;

        var srcApp = src.appearance && typeof src.appearance === "object" ? src.appearance : {};
        var sysApp = sys.appearance && typeof sys.appearance === "object" ? sys.appearance : {};
        var blur = Number(srcApp.blurStrength !== undefined ? srcApp.blurStrength
            : (sysApp.blurStrength !== undefined ? sysApp.blurStrength
                : (base.appearance ? base.appearance.blurStrength : root.defaultBlurStrength)));
        if (!isFinite(blur))
            blur = root.defaultBlurStrength;
        out.appearance.blurStrength = Math.max(root.blurStrengthMin, Math.min(root.blurStrengthMax, Math.round(blur)));

        var srcLauncher = src.launcher && typeof src.launcher === "object" ? src.launcher : {};
        var sysLauncher = sys.launcher && typeof sys.launcher === "object" ? sys.launcher : {};
        var showWeb = srcLauncher.showWebApps !== undefined
            ? srcLauncher.showWebApps
            : (sysLauncher.showWebApps !== undefined ? sysLauncher.showWebApps : true);
        out.launcher.showWebApps = showWeb === true;

        var srcTerminal = src.terminal && typeof src.terminal === "object" ? src.terminal : {};
        var sysTerminal = sys.terminal && typeof sys.terminal === "object" ? sys.terminal : {};
        var top = Number(srcTerminal.opacity !== undefined
            ? srcTerminal.opacity
            : (sysTerminal.opacity !== undefined ? sysTerminal.opacity : root.defaultTerminalOpacity));
        if (!isFinite(top))
            top = root.defaultTerminalOpacity;
        out.terminal.opacity = Math.max(root.terminalOpacityMin,
            Math.min(root.terminalOpacityMax, Math.round(top)));

        var srcBar = src.bar && typeof src.bar === "object" ? src.bar : {};
        var sysBar = sys.bar && typeof sys.bar === "object" ? sys.bar : {};
        var pins = root.validPins(srcBar.pins);
        if (pins === null)
            pins = root.validPins(sysBar.pins);
        if (pins === null)
            pins = root.validPins(base.bar.pins);
        out.bar.pins = pins;
        var wp = Number(srcBar.wideColumnPercent !== undefined ? srcBar.wideColumnPercent
            : (sysBar.wideColumnPercent !== undefined ? sysBar.wideColumnPercent : base.bar.wideColumnPercent));
        if (!isFinite(wp))
            wp = root.defaultWideColumnPercent;
        out.bar.wideColumnPercent = Math.max(root.wideColumnPercentMin, Math.min(root.wideColumnPercentMax, Math.round(wp)));
        var srcNotif = src.notifications && typeof src.notifications === "object" ? src.notifications : {};
        var sysNotif = sys.notifications && typeof sys.notifications === "object" ? sys.notifications : {};
        out.notifications.dnd = (srcNotif.dnd !== undefined ? srcNotif.dnd : (sysNotif.dnd !== undefined ? sysNotif.dnd : base.notifications.dnd)) === true;
        var srcSession = src.session && typeof src.session === "object" ? src.session : {};
        var sysSession = sys.session && typeof sys.session === "object" ? sys.session : {};
        var idle = Number(srcSession.idleLockMinutes !== undefined ? srcSession.idleLockMinutes
            : (sysSession.idleLockMinutes !== undefined ? sysSession.idleLockMinutes : root.defaultIdleLockMinutes));
        if (!isFinite(idle))
            idle = root.defaultIdleLockMinutes;
        out.session.idleLockMinutes = Math.max(root.idleLockMin, Math.min(root.idleLockMax, Math.round(idle)));
        return out;
    }

    function serialize() {
        return JSON.stringify(root.data, null, 2) + "\n";
    }

    function bootstrap() {
        bootstrapProc.running = true;
    }

    function startWatching() {
        if (settingsFile.path !== root.configPath)
            settingsFile.path = root.configPath;
        else
            settingsFile.reload();
    }

    function applyText(txt) {
        var parsed;
        try {
            parsed = JSON.parse(String(txt || ""));
        } catch (e) {
            root.errorText = "settings.json inválido: " + String(e);
            root.writeBlocked = true;
            root.loaded = true;
            return;
        }
        if (!parsed || typeof parsed !== "object") {
            root.errorText = "settings.json inválido: objeto esperado";
            root.writeBlocked = true;
            root.loaded = true;
            return;
        }
        var version = Number(parsed.configVersion || 0);
        if (version > root.schemaVersion) {
            root.errorText = "settings.json de versão futura (" + String(version) + ")";
            root.writeBlocked = true;
        } else if (version < root.schemaVersion) {
            // O CLI (`bitcubo-shell ensure`) migra com backup; o shell não
            // sobrescreve arquivo antigo por conta própria.
            root.errorText = "settings.json precisa de migração (versão " + String(version) + ")";
            root.writeBlocked = true;
        } else {
            root.writeBlocked = false;
            root.errorText = "";
        }
        root.data = root.normalize(parsed);
        root.loaded = true;
    }

    function save(mutate) {
        if (root.writeBlocked) {
            console.warn("bitcubo-shell: gravação bloqueada: " + root.errorText);
            return false;
        }
        var next = root.clone(root.data);
        mutate(next);
        root.data = root.normalize(next);
        root._saving = true;
        settingsFile.setText(root.serialize());
        return true;
    }

    function setTheme(value) {
        var v = value === "light" ? "light" : (value === "dark" ? "dark" : "");
        if (v.length === 0 || v === root.theme)
            return false;
        return root.save(function(d) { d.theme = v; });
    }

    function toggleTheme() {
        return root.setTheme(root.theme === "dark" ? "light" : "dark");
    }

    function setLanguage(value) {
        if (value !== "auto" && value !== "en_US" && value !== "pt_BR")
            return false;
        if (value === root.language)
            return false;
        return root.save(function(d) { d.language = value; });
    }

    function setBlurStrength(value) {
        var v = Number(value);
        if (!isFinite(v))
            return false;
        v = Math.max(root.blurStrengthMin, Math.min(root.blurStrengthMax, Math.round(v)));
        if (v === root.blurStrength)
            return false;
        return root.save(function(d) {
            if (!d.appearance)
                d.appearance = {};
            d.appearance.blurStrength = v;
        });
    }

    function setShowWebApps(value) {
        var v = value === true;
        if (v === root.showWebApps)
            return false;
        return root.save(function(d) {
            if (!d.launcher)
                d.launcher = {};
            d.launcher.showWebApps = v;
        });
    }

    function setTerminalOpacity(value) {
        var v = Number(value);
        if (!isFinite(v))
            return false;
        v = Math.max(root.terminalOpacityMin, Math.min(root.terminalOpacityMax, Math.round(v)));
        if (v === root.terminalOpacity)
            return false;
        return root.save(function(d) {
            if (!d.terminal)
                d.terminal = {};
            d.terminal.opacity = v;
        });
    }

    function setIdleLockMinutes(value) {
        var v = Number(value);
        if (!isFinite(v))
            return false;
        v = Math.max(root.idleLockMin, Math.min(root.idleLockMax, Math.round(v)));
        if (v === root.idleLockMinutes)
            return false;
        return root.save(function(d) {
            if (!d.session)
                d.session = {};
            d.session.idleLockMinutes = v;
        });
    }

    function setReduceMotion(value) {
        var v = value === true;
        if (v === root.reduceMotion)
            return false;
        return root.save(function(d) { d.reduceMotion = v; });
    }

    function setDnd(value) {
        var v = value === true;
        if (v === root.dnd)
            return false;
        return root.save(function(d) {
            if (!d.notifications)
                d.notifications = {};
            d.notifications.dnd = v;
        });
    }

    function toggleDnd() {
        return root.setDnd(!root.dnd);
    }

    function setWideColumnPercent(value) {
        var v = Number(value);
        if (!isFinite(v))
            return false;
        v = Math.max(root.wideColumnPercentMin, Math.min(root.wideColumnPercentMax, Math.round(v)));
        if (v === root.wideColumnPercent)
            return false;
        return root.save(function(d) {
            if (!d.bar)
                d.bar = {};
            d.bar.wideColumnPercent = v;
        });
    }

    function setPins(ids) {
        var normalized = root.validPins(ids);
        if (normalized === null)
            return false;
        var current = root.pinIds;
        if (normalized.length === current.length) {
            var same = true;
            for (var i = 0; i < normalized.length; i++) {
                if (normalized[i] !== current[i]) {
                    same = false;
                    break;
                }
            }
            if (same)
                return false;
        }
        return root.save(function(d) {
            if (!d.bar)
                d.bar = {};
            d.bar.pins = normalized;
        });
    }

    property Process bootstrapProc: Process {
        id: bootstrapProc
        running: false
        command: [
            "sh", "-c",
            "if command -v bitcubo-shell >/dev/null 2>&1; then bitcubo-shell ensure >/dev/null 2>&1; else mkdir -p \"$1\"; fi",
            "sh", root.configDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {}
        }
        onExited: root.startWatching()
    }

    property FileView settingsFile: FileView {
        id: settingsFile
        path: ""
        watchChanges: true
        printErrors: false
        onLoaded: root.applyText(settingsFile.text())
        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound) {
                root.data = root.normalize(root.builtinDefaults());
                root.loaded = true;
                root.writeBlocked = false;
                root._saving = true;
                settingsFile.setText(root.serialize());
            } else {
                root.errorText = "falha ao ler settings.json";
                root.writeBlocked = true;
                root.loaded = true;
            }
        }
        onFileChanged: settingsFile.reload()
        onSaved: root._saving = false
        onSaveFailed: function(error) {
            root._saving = false;
            root.errorText = "falha ao salvar settings.json";
        }
    }

    property FileView systemDefaultsFile: FileView {
        id: systemDefaultsFile
        path: root.systemDefaultsPath
        printErrors: false
        onLoaded: {
            try {
                var parsed = JSON.parse(systemDefaultsFile.text());
                if (parsed && typeof parsed === "object") {
                    root.systemDefaults = parsed;
                    root.data = root.normalize(root.data);
                }
            } catch (e) {}
        }
    }
}
