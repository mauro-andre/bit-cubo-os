import QtQuick
import Quickshell
import Quickshell.Io

// Estado mínimo do niri para o PoC da barra (polling; depois vira event-stream).
Item {
    id: root
    visible: false

    property var workspaces: []
    property var windows: []
    property var outputs: []
    property string errorText: ""

    function refresh() {
        if (!wsProc.running) wsProc.running = true;
        if (!winProc.running) winProc.running = true;
        if (!outProc.running) outProc.running = true;
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 700
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    readonly property var focusedOutput: {
        var ws = root.activeWorkspace;
        return ws ? String(ws.output || "") : "";
    }

    readonly property var activeWorkspace: {
        var list = root.workspaces || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i].is_focused && list[i].is_active) return list[i];
        }
        for (var j = 0; j < list.length; j++) {
            if (list[j].is_active) return list[j];
        }
        return null;
    }

    readonly property var workspaceDots: {
        var list = root.workspaces || [];
        var out = [];
        var outName = root.focusedOutput;
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            if (outName.length > 0 && String(w.output || "") !== outName) continue;
            out.push({
                "id": w.id,
                "idx": w.idx,
                "name": w.name,
                "active": w.is_active === true,
                "focused": w.is_focused === true,
                "urgent": w.is_urgent === true
            });
        }
        out.sort(function(a, b) { return Number(a.idx) - Number(b.idx); });
        return out;
    }

    readonly property var activeColumns: {
        var ws = root.activeWorkspace;
        if (!ws) return [];
        var wsId = ws.id;
        var arr = root.windows || [];
        var byCol = {};
        for (var i = 0; i < arr.length; i++) {
            var w = arr[i];
            if (String(w.workspace_id) !== String(wsId)) continue;
            if (w.is_floating || w.floating) continue;
            var pos = w.layout && w.layout.pos_in_scrolling_layout;
            var col = (pos && pos.length >= 1) ? Number(pos[0]) : 0;
            var row = (pos && pos.length >= 2) ? Number(pos[1]) : 0;
            if (!byCol[col]) byCol[col] = [];
            w.__row = row;
            byCol[col].push(w);
        }
        var cols = Object.keys(byCol).map(Number).sort(function(a, b) { return a - b; });
        var out = [];
        for (var c = 0; c < cols.length; c++) {
            var list = byCol[cols[c]];
            list.sort(function(a, b) { return a.__row - b.__row; });
            var active = null;
            var focused = false;
            for (var k = 0; k < list.length; k++) {
                if (list[k].is_focused) {
                    active = list[k];
                    focused = true;
                    break;
                }
            }
            if (!active) active = list[0];
            out.push({
                "key": "col_" + cols[c],
                "col": cols[c],
                "windows": list,
                "activeWindowId": active.id,
                "appId": String(active.app_id || ""),
                "title": String(active.title || ""),
                "count": list.length,
                "focused": focused
            });
        }
        return out;
    }

    function focusWorkspace(dot) {
        if (!dot) return;
        var ref = dot.name && String(dot.name).length > 0 ? String(dot.name) : String(dot.idx);
        Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", ref]);
    }

    function focusWindow(id) {
        Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(id)]);
    }

    function windowAction(id, action) {
        var cmd = "niri msg action focus-window --id " + String(id)
            + " && niri msg action " + action;
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    function setColumnWidth(id, percent) {
        root.windowAction(id, "set-column-width \"" + String(percent) + "%\"");
    }

    function closeWindow(id) {
        Quickshell.execDetached(["niri", "msg", "action", "close-window", "--id", String(id)]);
    }

    Process {
        id: wsProc
        command: ["niri", "msg", "--json", "workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(String(text || "[]"));
                    if (Array.isArray(parsed)) root.workspaces = parsed;
                } catch (e) {
                    root.errorText = String(e);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                var s = String(text || "").trim();
                if (s.length > 0) root.errorText = s;
            }
        }
    }

    Process {
        id: winProc
        command: ["niri", "msg", "--json", "windows"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(String(text || "[]"));
                    if (Array.isArray(parsed)) root.windows = parsed;
                } catch (e) {
                    root.errorText = String(e);
                }
            }
        }
    }

    Process {
        id: outProc
        command: ["niri", "msg", "--json", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(String(text || "{}"));
                    root.outputs = parsed || {};
                } catch (e) {}
            }
        }
    }
}
