pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Estado das conexões Wi-Fi salvas e do adaptador (MAC permanente/atual),
// obtido via `bitcubo-shell wifi info --json` (NetworkManager/nmcli).
// As ações de escrita entram numa fila e recarregam o estado ao terminar.
QtObject {
    id: root

    property bool active: false
    property bool loaded: false
    property string lastError: ""
    property var info: ({
        "available": false,
        "interface": "",
        "permanentMac": "",
        "currentMac": "",
        "driver": "",
        "product": "",
        "error": "",
        "connections": []
    })

    readonly property string shellCli: Quickshell.env("BITCUBO_SHELL_CLI") || "bitcubo-shell"
    readonly property bool available: root.info && root.info.available === true
    readonly property string ifaceName: String((root.info && root.info["interface"]) || "")
    readonly property string permanentMac: String((root.info && root.info.permanentMac) || "")
    readonly property string currentMac: String((root.info && root.info.currentMac) || "")
    readonly property string driver: String((root.info && root.info.driver) || "")
    readonly property string product: String((root.info && root.info.product) || "")
    readonly property var connections: {
        var list = root.info && root.info.connections;
        return Array.isArray(list) ? list : [];
    }

    property bool _infoRunning: false
    property bool _actionRunning: false
    property var _queue: []

    onActiveChanged: {
        if (root.active)
            root.refresh();
    }

    function refresh(force) {
        if (root._infoRunning && !force)
            return;
        if (infoProc.running)
            return;
        root._infoRunning = true;
        infoProc.running = true;
    }

    function clearError() {
        root.lastError = "";
    }

    function _enqueue(args) {
        var q = root._queue.slice();
        q.push(args);
        root._queue = q;
        root._runNextAction();
    }

    function _runNextAction() {
        if (root._actionRunning || root._queue.length === 0)
            return;
        var args = root._queue[0];
        root._queue = root._queue.slice(1);
        root._actionRunning = true;
        actionProc.command = [root.shellCli].concat(args);
        actionProc.running = true;
    }

    function setConnectionMac(uuid, mode, mac) {
        var args = ["wifi", "set-mac", String(uuid), String(mode)];
        if (String(mode) === "manual")
            args.push(String(mac || ""));
        root._enqueue(args);
    }

    function reconnect(uuid) {
        root._enqueue(["wifi", "reconnect", String(uuid)]);
    }

    function setAutoconnect(uuid, on) {
        root._enqueue(["wifi", "set-autoconnect", String(uuid), on === true ? "on" : "off"]);
    }

    function setPowersave(uuid, value) {
        root._enqueue(["wifi", "set-powersave", String(uuid), String(value)]);
    }

    property Process infoProc: Process {
        command: [root.shellCli, "wifi", "info", "--json"]
        stdout: StdioCollector {
            id: infoOut
            onStreamFinished: {}
        }
        stderr: StdioCollector {
            id: infoErr
            onStreamFinished: {}
        }
        onExited: function(exitCode) {
            root._infoRunning = false;
            if (exitCode === 0) {
                try {
                    var parsed = JSON.parse(String(infoOut.text || "{}"));
                    if (parsed && typeof parsed === "object") {
                        root.info = parsed;
                        root.loaded = true;
                        root.lastError = String(parsed.error || "");
                    }
                } catch (e) {
                    root.lastError = String(e);
                }
            } else {
                var err = String(infoErr.text || infoOut.text || "").trim();
                var lines = err.split("\n");
                root.lastError = lines.length > 0 ? String(lines[lines.length - 1] || "") : "";
            }
        }
    }

    property Process actionProc: Process {
        command: []
        stdout: StdioCollector {
            id: actionOut
            onStreamFinished: {}
        }
        stderr: StdioCollector {
            id: actionErr
            onStreamFinished: {}
        }
        onExited: function(exitCode) {
            root._actionRunning = false;
            if (exitCode !== 0) {
                var raw = String(actionErr.text || actionOut.text || "").trim();
                var lines = raw.split("\n");
                root.lastError = lines.length > 0 ? String(lines[lines.length - 1] || "") : "";
            } else {
                root.lastError = "";
            }
            if (root._queue.length > 0) {
                root._runNextAction();
            } else {
                root.refresh(true);
            }
        }
    }
}
