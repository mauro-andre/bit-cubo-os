import QtQuick
import Quickshell
import Quickshell.Io

// Adaptador niri do Bit Cubo Shell.
// Estado via `niri msg --json event-stream` (tempo real, sem polling contínuo),
// com reconexão automática e leitura inicial de outputs.
Item {
    id: root
    visible: false

    property var workspaces: []
    property var windows: []
    property var outputs: ({})
    property var keyboardLayouts: ({ "names": [], "current_idx": 0 })

    property bool connected: false
    property string errorText: ""
    // Área ocupada pela barra (para detectar maximizado até as bordas).
    property int reservedTop: 40
    property int wideColumnPercent: 65
    property int defaultColumnPercent: 50

    // ── Consultas reativas ──────────────────────────────────────────────

    readonly property var focusedOutput: {
        var ws = root.activeWorkspace;
        return ws ? String(ws.output || "") : "";
    }

    readonly property var activeWorkspace: {
        var list = root.workspaces || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i].is_focused && list[i].is_active)
                return list[i];
        }
        for (var j = 0; j < list.length; j++) {
            if (list[j].is_focused)
                return list[j];
        }
        for (var k = 0; k < list.length; k++) {
            if (list[k].is_active)
                return list[k];
        }
        return null;
    }

    // Workspace ativo/visível em uma saída específica (cada monitor tem o seu).
    function activeWorkspaceFor(outputName) {
        var outName = String(outputName || "");
        var list = root.workspaces || [];
        if (outName.length > 0) {
            for (var i = 0; i < list.length; i++) {
                if (String(list[i].output || "") === outName && list[i].is_active === true)
                    return list[i];
            }
            for (var j = 0; j < list.length; j++) {
                if (String(list[j].output || "") === outName)
                    return list[j];
            }
        }
        return root.activeWorkspace;
    }

    function workspaceDotsFor(outputName) {
        var list = root.workspaces || [];
        var outName = String(outputName || "");
        if (outName.length === 0)
            outName = root.focusedOutput;
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            if (outName.length > 0 && String(w.output || "") !== outName)
                continue;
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
        if (out.length > 5) {
            var activeIdx = 0;
            for (var j = 0; j < out.length; j++) {
                if (out[j].focused || out[j].active) {
                    activeIdx = j;
                    break;
                }
            }
            var start = Math.max(0, Math.min(out.length - 5, activeIdx - 2));
            return out.slice(start, start + 5);
        }
        return out;
    }

    readonly property var workspaceDots: root.workspaceDotsFor(root.focusedOutput)

    function outputForWorkspace(ws) {
        if (!ws || !root.outputs)
            return null;
        var name = String(ws.output || "");
        return name.length > 0 ? (root.outputs[name] || null) : null;
    }

    function columnModeFor(win, ws) {
        var st = {
            "floating": !!(win && win.is_floating),
            "fullscreen": false,
            "edgeMax": false,
            "columnMax": false,
            "wide": false,
            "mode": "normal"
        };
        if (!win || st.floating)
            return st;
        var out = root.outputForWorkspace(ws);
        var logical = out && out.logical ? out.logical : null;
        if (!logical || !win.layout || !win.layout.tile_size)
            return st;
        var tw = Number(win.layout.tile_size[0]);
        var th = Number(win.layout.tile_size[1]);
        var ow = Number(logical.width);
        var oh = Number(logical.height);
        if (!(ow > 0 && oh > 0))
            return st;
        var aw = ow;
        var ah = Math.max(1, oh - root.reservedTop);
        st.fullscreen = tw >= ow - 0.75 && th >= oh - 0.75;
        // niri 26.04 não expõe flags de maximizado no IPC: maximizado até as
        // bordas ocupa toda a work area (sem gaps); coluna maximizada mantém
        // os gaps; fullscreen cobre o output inteiro.
        st.edgeMax = !st.fullscreen
            && tw >= aw - 2.5
            && Math.abs(th - ah) <= 4.5
            && th < oh - 0.75;
        st.columnMax = !st.fullscreen && !st.edgeMax && tw >= aw * 0.92;
        var wideRatio = root.wideColumnPercent / 100.0;
        st.wide = !st.fullscreen && !st.edgeMax && !st.columnMax
            && aw > 0 && Math.abs((tw / aw) - wideRatio) <= 0.035;
        st.mode = (st.fullscreen || st.edgeMax || st.columnMax) ? "max" : (st.wide ? "wide" : "normal");
        return st;
    }

    function columnsForWorkspace(ws) {
        if (!ws)
            return [];
        var wsId = String(ws.id);
        var arr = root.windows || [];
        var byCol = {};
        var floatingWins = [];
        for (var i = 0; i < arr.length; i++) {
            var w = arr[i];
            if (String(w.workspace_id) !== wsId)
                continue;
            if (w.is_floating || w.floating) {
                floatingWins.push(w);
                continue;
            }
            var pos = w.layout && w.layout.pos_in_scrolling_layout;
            var col = (pos && pos.length >= 1) ? Number(pos[0]) : 0;
            var row = (pos && pos.length >= 2) ? Number(pos[1]) : 0;
            if (!byCol[col])
                byCol[col] = [];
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
            if (!active && ws.active_window_id !== undefined && ws.active_window_id !== null) {
                for (var m = 0; m < list.length; m++) {
                    if (String(list[m].id) === String(ws.active_window_id)) {
                        active = list[m];
                        break;
                    }
                }
            }
            if (!active)
                active = list[0];
            var state = root.columnModeFor(active, ws);
            out.push({
                "key": "col_" + cols[c],
                "col": cols[c],
                "windows": list,
                "activeWindowId": active.id,
                "appId": String(active.app_id || ""),
                "title": String(active.title || ""),
                "count": list.length,
                "focused": focused,
                "floating": false,
                "mode": state.mode,
                "state": state
            });
        }
        floatingWins.sort(function(a, b) { return Number(a.id) - Number(b.id); });
        for (var f = 0; f < floatingWins.length; f++) {
            var fw = floatingWins[f];
            var fstate = root.columnModeFor(fw, ws);
            out.push({
                "key": "float_" + fw.id,
                "col": 100000 + f,
                "windows": [fw],
                "activeWindowId": fw.id,
                "appId": String(fw.app_id || ""),
                "title": String(fw.title || ""),
                "count": 1,
                "focused": fw.is_focused === true,
                "floating": true,
                "mode": fstate.mode,
                "state": fstate
            });
        }
        return out;
    }

    function activeColumnsFor(outputName) {
        return root.columnsForWorkspace(root.activeWorkspaceFor(outputName));
    }

    readonly property var activeColumns: root.columnsForWorkspace(root.activeWorkspace)

    function focusedWindow() {
        var list = root.windows || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i].is_focused)
                return list[i];
        }
        return null;
    }

    // ── Ações niri ──────────────────────────────────────────────────────

    function runAction(args) {
        Quickshell.execDetached(["niri", "msg", "action"].concat(args));
    }

    function focusWorkspace(dot) {
        if (!dot)
            return;
        var ref = dot.name && String(dot.name).length > 0 ? String(dot.name) : String(dot.idx);
        runAction(["focus-workspace", ref]);
    }

    function focusWindow(id) {
        if (id === undefined || id === null)
            return;
        runAction(["focus-window", "--id", String(id)]);
    }

    function closeWindow(id) {
        if (id === undefined || id === null)
            return;
        runAction(["close-window", "--id", String(id)]);
    }

    function windowActions(id, actions) {
        if (id === undefined || id === null || !actions || actions.length === 0)
            return;
        var cmd = "niri msg action focus-window --id " + String(id);
        for (var i = 0; i < actions.length; i++)
            cmd += " && niri msg action " + actions[i];
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    function cycleColumn(col) {
        if (!col || !col.activeWindowId)
            return;
        var id = col.activeWindowId;
        if (col.floating) {
            windowActions(id, ["maximize-window-to-edges"]);
            return;
        }
        var st = col.state || {};
        if (st.fullscreen) {
            windowActions(id, ["fullscreen-window"]);
            return;
        }
        if (st.edgeMax) {
            windowActions(id, [
                "maximize-window-to-edges",
                "set-column-width \"" + String(root.defaultColumnPercent) + "%\""
            ]);
            return;
        }
        if (st.columnMax) {
            windowActions(id, [
                "maximize-column",
                "set-column-width \"" + String(root.defaultColumnPercent) + "%\""
            ]);
            return;
        }
        if (st.wide) {
            windowActions(id, ["maximize-window-to-edges"]);
            return;
        }
        windowActions(id, ["set-column-width \"" + String(root.wideColumnPercent) + "%\""]);
    }

    function setColumnPercent(col, percent) {
        if (!col || !col.activeWindowId || col.floating)
            return;
        var actions = [];
        var st = col.state || {};
        if (st.fullscreen)
            actions.push("fullscreen-window");
        if (st.edgeMax)
            actions.push("maximize-window-to-edges");
        if (st.columnMax)
            actions.push("maximize-column");
        actions.push("set-column-width \"" + String(Math.round(percent)) + "%\"");
        windowActions(col.activeWindowId, actions);
    }

    function toggleMaximizeColumn(winId, state, floating) {
        if (winId === undefined || winId === null)
            return;
        if (floating) {
            windowActions(winId, ["maximize-window-to-edges"]);
            return;
        }
        var st = state || {};
        if (st.fullscreen) {
            windowActions(winId, ["fullscreen-window"]);
            return;
        }
        if (st.edgeMax) {
            windowActions(winId, [
                "maximize-window-to-edges",
                "set-column-width \"" + String(root.defaultColumnPercent) + "%\""
            ]);
            return;
        }
        if (st.columnMax) {
            windowActions(winId, [
                "maximize-column",
                "set-column-width \"" + String(root.defaultColumnPercent) + "%\""
            ]);
            return;
        }
        windowActions(winId, ["maximize-window-to-edges"]);
    }

    function toggleFullscreen(winId) {
        if (winId === undefined || winId === null)
            return;
        windowActions(winId, ["fullscreen-window"]);
    }

    function toggleFloating(winId) {
        if (winId === undefined || winId === null)
            return;
        windowActions(winId, ["toggle-window-floating"]);
    }

    function moveColumn(winId, toIndex) {
        if (winId === undefined || winId === null)
            return;
        windowActions(winId, ["move-column-to-index " + String(Math.max(1, Math.round(toIndex) + 1))]);
    }

    function moveWindowToWorkspace(winId, ws) {
        if (winId === undefined || winId === null || !ws)
            return;
        var ref = ws.name && String(ws.name).length > 0 ? String(ws.name) : String(ws.idx);
        windowActions(winId, ["move-window-to-workspace \"" + ref + "\""]);
    }

    // ── Processos ───────────────────────────────────────────────────────

    Process {
        id: outputsProc
        command: ["niri", "msg", "--json", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(String(text || "{}"));
                    if (parsed && typeof parsed === "object")
                        root.outputs = parsed;
                } catch (e) {
                    root.errorText = String(e);
                }
            }
        }
    }

    function refreshKeyboardLayouts() {
        if (!layoutsProc.running)
            layoutsProc.running = true;
    }

    Process {
        id: layoutsProc
        command: ["niri", "msg", "--json", "keyboard-layouts"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(String(text || "{}"));
                    if (parsed && typeof parsed === "object" && parsed.names)
                        root.keyboardLayouts = parsed;
                } catch (e) {}
            }
        }
    }

    Process {
        id: streamProc
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                root.handleEventLine(line);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                var s = String(text || "").trim();
                if (s.length > 0)
                    root.errorText = s;
            }
        }
        onStarted: {
            root.connected = true;
            root.errorText = "";
            if (!outputsProc.running)
                outputsProc.running = true;
            if (!layoutsProc.running)
                layoutsProc.running = true;
        }
        onExited: {
            root.connected = false;
            retryTimer.restart();
        }
    }

    Timer {
        id: retryTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!streamProc.running)
                streamProc.running = true;
        }
    }

    Component.onCompleted: {
        outputsProc.running = true;
        layoutsProc.running = true;
        streamProc.running = true;
    }

    // ── Eventos ─────────────────────────────────────────────────────────

    function handleEventLine(line) {
        var raw = String(line || "").trim();
        if (raw.length === 0)
            return;
        var ev;
        try {
            ev = JSON.parse(raw);
        } catch (e) {
            root.errorText = "event-stream: " + String(e);
            return;
        }
        if (!ev || typeof ev !== "object")
            return;
        var name = Object.keys(ev)[0];
        var data = ev[name] || {};
        switch (name) {
        case "WorkspacesChanged":
            root.workspaces = Array.isArray(data.workspaces) ? data.workspaces : [];
            break;
        case "WindowsChanged":
            root.windows = Array.isArray(data.windows) ? data.windows : [];
            break;
        case "WindowOpenedOrChanged":
            if (data.window)
                root.upsertWindow(data.window);
            break;
        case "WindowClosed":
            root.removeWindow(data.id);
            break;
        case "WindowLayoutsChanged":
            root.applyLayouts(data.changes || []);
            break;
        case "WindowFocusChanged":
            root.applyFocus(data.id === undefined ? null : data.id);
            break;
        case "WorkspaceActivated":
            root.applyWorkspaceActivated(data.id, data.focused === true);
            break;
        case "WorkspaceActiveWindowChanged":
            root.applyWorkspaceActiveWindow(data.workspace_id, data.active_window_id);
            break;
        case "WorkspaceUrgencyChanged":
            root.updateWorkspace(data.id, { "is_urgent": data.urgent === true });
            break;
        case "WindowUrgencyChanged":
            root.updateWindow(data.id, { "is_urgent": data.urgent === true });
            break;
        case "KeyboardLayoutsChanged":
            root.keyboardLayouts = data.keyboard_layouts || { "names": [], "current_idx": 0 };
            break;
        case "OutputsChanged":
            if (data.outputs && typeof data.outputs === "object")
                root.outputs = data.outputs;
            else if (!outputsProc.running)
                outputsProc.running = true;
            break;
        default:
            break;
        }
    }

    function upsertWindow(win) {
        if (!win)
            return;
        var arr = (root.windows || []).slice();
        var found = false;
        // Uma janela nova/focada pode chegar sem WindowFocusChanged: garante
        // que só ela fique marcada como focada.
        if (win.is_focused === true) {
            arr = arr.map(function(w) {
                if (w.is_focused !== true)
                    return w;
                var copy = {};
                for (var key in w)
                    copy[key] = w[key];
                copy.is_focused = false;
                return copy;
            });
        }
        for (var i = 0; i < arr.length; i++) {
            if (String(arr[i].id) === String(win.id)) {
                arr[i] = win;
                found = true;
                break;
            }
        }
        if (!found)
            arr.push(win);
        root.windows = arr;
    }

    function removeWindow(id) {
        var arr = (root.windows || []).filter(function(w) {
            return String(w.id) !== String(id);
        });
        root.windows = arr;
    }

    function applyLayouts(changes) {
        if (!changes || changes.length === 0)
            return;
        var arr = (root.windows || []).slice();
        var changed = false;
        for (var i = 0; i < changes.length; i++) {
            var ch = changes[i];
            if (!ch || ch.length < 2)
                continue;
            var id = ch[0];
            var layout = ch[1];
            for (var j = 0; j < arr.length; j++) {
                if (String(arr[j].id) === String(id)) {
                    var copy = {};
                    for (var key in arr[j])
                        copy[key] = arr[j][key];
                    copy.layout = layout;
                    arr[j] = copy;
                    changed = true;
                    break;
                }
            }
        }
        if (changed)
            root.windows = arr;
    }

    function applyFocus(id) {
        var arr = (root.windows || []).map(function(w) {
            if (w.is_focused === (id !== null && String(w.id) === String(id)))
                return w;
            var copy = {};
            for (var key in w)
                copy[key] = w[key];
            copy.is_focused = (id !== null && String(w.id) === String(id));
            return copy;
        });
        root.windows = arr;
        // mantém o active_window_id do workspace coerente mesmo se o evento
        // específico do workspace não chegar.
        var ws = root.activeWorkspace;
        if (ws && id !== null) {
            var wsId = String(ws.id);
            var target = null;
            for (var i = 0; i < arr.length; i++) {
                if (String(arr[i].id) === String(id)) {
                    target = arr[i];
                    break;
                }
            }
            if (target && String(target.workspace_id) === wsId)
                root.updateWorkspace(ws.id, { "active_window_id": id });
        }
    }

    function applyWorkspaceActivated(id, focused) {
        var arr = (root.workspaces || []).slice();
        var target = null;
        for (var i = 0; i < arr.length; i++) {
            if (String(arr[i].id) === String(id)) {
                target = arr[i];
                break;
            }
        }
        if (!target)
            return;
        var out = String(target.output || "");
        for (var j = 0; j < arr.length; j++) {
            var w = arr[j];
            var copy = {};
            for (var key in w)
                copy[key] = w[key];
            var sameOut = String(w.output || "") === out;
            if (sameOut)
                copy.is_active = String(copy.id) === String(id);
            if (focused)
                copy.is_focused = String(copy.id) === String(id);
            else if (sameOut)
                copy.is_focused = false;
            arr[j] = copy;
        }
        root.workspaces = arr;
    }

    function applyWorkspaceActiveWindow(wsId, winId) {
        root.updateWorkspace(wsId, { "active_window_id": winId });
    }

    function updateWorkspace(id, patch) {
        var arr = (root.workspaces || []).map(function(w) {
            if (String(w.id) !== String(id))
                return w;
            var copy = {};
            for (var key in w)
                copy[key] = w[key];
            for (var p in patch)
                copy[p] = patch[p];
            return copy;
        });
        root.workspaces = arr;
    }

    function updateWindow(id, patch) {
        var arr = (root.windows || []).map(function(w) {
            if (String(w.id) !== String(id))
                return w;
            var copy = {};
            for (var key in w)
                copy[key] = w[key];
            for (var p in patch)
                copy[p] = patch[p];
            return copy;
        });
        root.windows = arr;
    }
}
