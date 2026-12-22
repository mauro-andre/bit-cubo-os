import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Modules.Plugins

// bitcuboWindows — daemon: o niri 26.04 atende pedidos de maximize dos apps
// (clique duplo no título/abas do Chromium, botão maximizar de apps CSD) como
// "maximizado até as bordas" (sem gaps/bordas, colado nas bordas da tela).
// A marca prefere o "maximize-column" do niri (Mod+F): a coluna ocupa a largura
// toda mantendo gaps e borda. Este daemon converte o pedido em maximize-column
// e alterna de volta no próximo clique duplo (o app continua achando que não
// está maximizado, então manda set_maximized de novo; o toggle da coluna resolve).
PluginComponent {
    id: root

    property bool busy: false
    property var suppressEdge: ({})
    property var pending: null

    function outputForWindow(w) {
        if (!NiriService || !NiriService.allWorkspaces || !NiriService.outputs)
            return null;
        var ws = null;
        var allWs = NiriService.allWorkspaces || [];
        for (var i = 0; i < allWs.length; i++) {
            if (allWs[i] && String(allWs[i].id) === String(w.workspace_id)) {
                ws = allWs[i];
                break;
            }
        }
        if (!ws || !ws.output)
            return null;
        return NiriService.outputs[ws.output] || null;
    }

    function isEdgeMax(w, out) {
        if (!out || !out.logical || !w.layout || !w.layout.tile_size || w.is_floating)
            return false;
        var tw = w.layout.tile_size[0];
        var th = w.layout.tile_size[1];
        var ow = out.logical.width;
        var oh = out.logical.height;
        // maximizado-até-bordas: largura total do output e abaixo da barra
        // (fullscreen ocupa a altura toda e fica de fora).
        return Math.abs(tw - ow) <= 0.75 && th > oh * 0.5 && th < oh - 1.0;
    }

    function schedule(delay) {
        if (root.busy)
            return;
        checkTimer.interval = delay === undefined ? 80 : delay;
        checkTimer.restart();
    }

    function evaluate() {
        if (root.busy || !NiriService || !NiriService.windows)
            return;
        var wins = NiriService.windows || [];
        var seen = {};
        var target = null;
        for (var i = 0; i < wins.length; i++) {
            var w = wins[i];
            if (!w)
                continue;
            var key = String(w.id);
            seen[key] = true;
            var out = root.outputForWindow(w);
            if (!out)
                continue;
            if (root.isEdgeMax(w, out)) {
                if (!root.suppressEdge[key] && target === null)
                    target = w;
            } else if (root.suppressEdge[key]) {
                delete root.suppressEdge[key];
            }
        }
        for (var s in root.suppressEdge) {
            if (seen[s] === undefined)
                delete root.suppressEdge[s];
        }
        if (target !== null) {
            root.convert(target.id);
            return;
        }
    }

    function convert(windowId) {
        root.busy = true;
        root.suppressEdge[String(windowId)] = true;
        actionProc.command = ["sh", "-c",
            "niri msg action maximize-window-to-edges --id " + windowId +
            " && niri msg action focus-window --id " + windowId +
            " && niri msg action maximize-column"];
        actionProc.running = true;
    }

    Process {
        id: actionProc
        onExited: exitCode => {
            root.busy = false;
            root.schedule(180);
        }
    }

    Timer {
        id: checkTimer
        repeat: false
        interval: 80
        onTriggered: root.evaluate()
    }

    Connections {
        target: NiriService
        function onWindowsChanged() { root.schedule(80); }
        function onAllWorkspacesChanged() { root.schedule(120); }
        function onOutputsChanged() { root.schedule(120); }
    }

    Component.onCompleted: root.schedule(500)
}
