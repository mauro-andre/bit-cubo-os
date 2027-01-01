import QtQuick
import QtQuick.Layouts
import Quickshell
import "../bitcubo-ui"

// Mapa interativo de arranjo dos monitores (coordenadas lógicas do niri).
// Arraste um monitor: ao soltar, ele encaixa nas bordas dos vizinhos e o
// layout completo é enviado via arrangeRequested("<saída>=x,y;...").
Item {
    id: root

    property var outputs: []
    property string focusedOutput: ""
    property bool interactive: true

    property string dragName: ""
    property real dragRawX: 0
    property real dragRawY: 0
    property bool dragging: false
    property real dragStartX: 0
    property real dragStartY: 0
    property real pressSceneX: 0
    property real pressSceneY: 0

    property string pendingName: ""
    property var pendingPositions: ({})

    signal arrangeRequested(string spec)

    implicitHeight: 236
    height: 236

    readonly property real pad: 14
    readonly property real mapW: Math.max(60, width - pad * 2)
    readonly property real mapH: Math.max(60, height - pad * 2)

    readonly property var layoutOutputs: {
        var out = [];
        var src = root.outputs || [];
        for (var i = 0; i < src.length; i++) {
            var o = src[i];
            if (!o)
                continue;
            var nm = String(o.name || "");
            var x = Number(o.x || 0);
            var y = Number(o.y || 0);
            if (root.pendingName.length > 0 && nm === root.pendingName
                && root.pendingPositions && root.pendingPositions[nm]) {
                x = Number(root.pendingPositions[nm].x);
                y = Number(root.pendingPositions[nm].y);
            }
            out.push({
                "name": nm,
                "x": x,
                "y": y,
                "w": Math.max(1, Number(o.width || 0)),
                "h": Math.max(1, Number(o.height || 0)),
                "focused": nm === String(root.focusedOutput || "")
            });
        }
        return out;
    }

    readonly property var mapGeometry: {
        var list = root.layoutOutputs;
        if (list.length === 0) {
            return { "minX": 0, "minY": 0, "scale": 1, "offX": root.pad, "offY": root.pad };
        }
        var minX = list[0].x;
        var minY = list[0].y;
        var maxX = list[0].x + list[0].w;
        var maxY = list[0].y + list[0].h;
        for (var i = 1; i < list.length; i++) {
            minX = Math.min(minX, list[i].x);
            minY = Math.min(minY, list[i].y);
            maxX = Math.max(maxX, list[i].x + list[i].w);
            maxY = Math.max(maxY, list[i].y + list[i].h);
        }
        var bw = Math.max(1, maxX - minX);
        var bh = Math.max(1, maxY - minY);
        var scale = Math.min(root.mapW / bw, root.mapH / bh);
        var offX = root.pad + (root.mapW - bw * scale) / 2;
        var offY = root.pad + (root.mapH - bh * scale) / 2;
        return {
            "minX": minX, "minY": minY, "scale": scale,
            "offX": offX, "offY": offY
        };
    }

    // Retângulo no mapa de um output; durante o arraste usa a posição
    // preliminar sem alterar o modelo do Repeater (preserva o delegate ativo).
    function rectForItem(o) {
        var x = Number(o.x || 0);
        var y = Number(o.y || 0);
        if (root.dragging && root.dragName.length > 0 && o.name === root.dragName) {
            x = root.dragRawX;
            y = root.dragRawY;
        }
        var g = root.mapGeometry;
        return {
            "x": g.offX + (x - g.minX) * g.scale,
            "y": g.offY + (y - g.minY) * g.scale,
            "w": Math.max(22, Number(o.w || 1) * g.scale),
            "h": Math.max(18, Number(o.h || 1) * g.scale)
        };
    }

    function findOutput(name) {
        var list = root.layoutOutputs;
        for (var i = 0; i < list.length; i++) {
            if (list[i].name === name)
                return list[i];
        }
        return null;
    }

    function round10(v) {
        return Math.round(Number(v || 0) / 10) * 10;
    }

    function rectsOverlap(ax, ay, aw, ah, bx, by, bw, bh) {
        return ax < bx + bw - 0.5 && ax + aw > bx + 0.5
            && ay < by + bh - 0.5 && ay + ah > by + 0.5;
    }

    function overlapsAny(name, x, y, w, h, others) {
        for (var i = 0; i < others.length; i++) {
            var o = others[i];
            if (o.name === name)
                continue;
            if (rectsOverlap(x, y, w, h, o.x, o.y, o.w, o.h))
                return true;
        }
        return false;
    }

    function overlapArea(ax, ay, aw, ah, bx, by, bw, bh) {
        var ix = Math.max(0, Math.min(ax + aw, bx + bw) - Math.max(ax, bx));
        var iy = Math.max(0, Math.min(ay + ah, by + bh) - Math.max(ay, by));
        return ix * iy;
    }

    function snapPosition(name, rawX, rawY) {
        var me = root.findOutput(name);
        if (!me)
            return { "x": root.round10(rawX), "y": root.round10(rawY) };
        var w = me.w;
        var h = me.h;
        var others = [];
        var all = root.layoutOutputs;
        for (var i = 0; i < all.length; i++) {
            if (all[i].name !== name)
                others.push(all[i]);
        }
        if (others.length === 0)
            return { "x": root.round10(rawX), "y": root.round10(rawY) };

        var rawCX = rawX + w / 2;
        var rawCY = rawY + h / 2;

        // Preferência direcional quando o arraste cai sobre outro monitor.
        var overlapped = null;
        var bestArea = 0;
        for (var oi = 0; oi < others.length; oi++) {
            var oo = others[oi];
            var area = root.overlapArea(rawX, rawY, w, h, oo.x, oo.y, oo.w, oo.h);
            if (area > bestArea) {
                bestArea = area;
                overlapped = oo;
            }
        }
        var preferred = "";
        if (overlapped) {
            var dx = rawCX - (overlapped.x + overlapped.w / 2);
            var dy = rawCY - (overlapped.y + overlapped.h / 2);
            var hs = Math.abs(dx) / Math.max(1, (overlapped.w + w) / 2);
            var vs = Math.abs(dy) / Math.max(1, (overlapped.h + h) / 2);
            if (hs >= vs)
                preferred = dx >= 0 ? "right" : "left";
            else
                preferred = dy >= 0 ? "below" : "above";
        }

        var candidates = [];
        for (var ci = 0; ci < others.length; ci++) {
            var o = others[ci];
            var cy = o.y + Math.round((o.h - h) / 2);
            var cx = o.x + Math.round((o.w - w) / 2);
            var sides = [
                { "side": "right", "x": o.x + o.w, "y": cy },
                { "side": "left", "x": o.x - w, "y": cy },
                { "side": "below", "x": cx, "y": o.y + o.h },
                { "side": "above", "x": cx, "y": o.y - h }
            ];
            for (var si = 0; si < sides.length; si++) {
                var c = sides[si];
                c.owner = o.name;
                candidates.push(c);
            }
        }

        function valid(c) {
            return !root.overlapsAny(name, c.x, c.y, w, h, others);
        }
        function dist(c) {
            var ddx = (c.x + w / 2) - rawCX;
            var ddy = (c.y + h / 2) - rawCY;
            return ddx * ddx + ddy * ddy;
        }

        if (preferred.length > 0 && overlapped) {
            for (var pc = candidates.length - 1; pc >= 0; pc--) {
                var cand = candidates[pc];
                if (cand.owner === overlapped.name && cand.side === preferred && valid(cand))
                    return { "x": root.round10(cand.x), "y": root.round10(cand.y) };
            }
        }

        var validCandidates = candidates.filter(valid);
        if (validCandidates.length > 0) {
            validCandidates.sort(function(a, b) { return dist(a) - dist(b); });
            var best = validCandidates[0];
            // Só encaixa se estiver razoavelmente perto; caso contrário mantém livre.
            var limitX = Math.max(120, w * 0.55);
            var limitY = Math.max(120, h * 0.55);
            var bcx = best.x + w / 2;
            var bcy = best.y + h / 2;
            if (Math.abs(bcx - rawCX) <= limitX && Math.abs(bcy - rawCY) <= limitY)
                return { "x": root.round10(best.x), "y": root.round10(best.y) };
        }

        var free = { "x": root.round10(rawX), "y": root.round10(rawY) };
        if (root.overlapsAny(name, free.x, free.y, w, h, others) && validCandidates.length > 0) {
            validCandidates.sort(function(a, b) { return dist(a) - dist(b); });
            return { "x": root.round10(validCandidates[0].x), "y": root.round10(validCandidates[0].y) };
        }
        return free;
    }

    function beginDrag(name, px, py) {
        var o = root.findOutput(name);
        if (!o)
            return;
        root.dragging = true;
        root.dragName = name;
        root.dragStartX = o.x;
        root.dragStartY = o.y;
        root.dragRawX = o.x;
        root.dragRawY = o.y;
        root.pressSceneX = px;
        root.pressSceneY = py;
    }

    function updateDrag(name, px, py) {
        if (!root.dragging || root.dragName !== name)
            return;
        var scale = root.mapGeometry.scale || 1;
        var rx = root.dragStartX + (px - root.pressSceneX) / scale;
        var ry = root.dragStartY + (py - root.pressSceneY) / scale;
        var snapped = root.snapPosition(name, rx, ry);
        var me = root.findOutput(name);
        if (me) {
            root.dragRawX = Math.max(-40000, Math.min(40000, snapped.x));
            root.dragRawY = Math.max(-40000, Math.min(40000, snapped.y));
        }
    }

    function finishDrag() {
        var name = root.dragName;
        if (!root.dragging || name.length === 0) {
            root.cancelDrag();
            return;
        }
        var x = root.round10(root.dragRawX);
        var y = root.round10(root.dragRawY);
        var list = root.layoutOutputs;
        var placed = [];
        var minX = null;
        var minY = null;
        var i;
        for (i = 0; i < list.length; i++) {
            var o = list[i];
            var ox = o.name === name ? x : root.round10(o.x);
            var oy = o.name === name ? y : root.round10(o.y);
            placed.push({ "name": o.name, "x": ox, "y": oy });
            if (minX === null || ox < minX)
                minX = ox;
            if (minY === null || oy < minY)
                minY = oy;
        }
        // Normaliza o arranjo para o canto (0,0) lógico, sem deixar buracos
        // vazios quando um monitor é movido para o lado oposto.
        var parts = [];
        var pp = {};
        for (i = 0; i < placed.length; i++) {
            var nx = placed[i].x - minX;
            var ny = placed[i].y - minY;
            parts.push(placed[i].name + "=" + String(nx) + "," + String(ny));
            if (placed[i].name === name)
                pp[name] = { "x": nx, "y": ny };
        }
        root.pendingName = name;
        root.pendingPositions = pp;
        root.dragging = false;
        root.dragName = "";
        pendingTimer.restart();
        root.arrangeRequested(parts.join(";"));
    }

    function cancelDrag() {
        root.dragging = false;
        root.dragName = "";
    }

    Timer {
        id: pendingTimer
        interval: 1400
        repeat: false
        onTriggered: {
            root.pendingName = "";
            root.pendingPositions = ({});
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusLg
        color: Theme.withAlpha(Theme.bgHigh, 0.30)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.55)
    }

    Text {
        anchors.centerIn: parent
        visible: root.layoutOutputs.length === 0
        text: I18n.tr("settings.displayArrangementEmpty")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionWeight
    }

    Repeater {
        model: root.layoutOutputs

        delegate: Rectangle {
            id: mon
            property var out: modelData
            readonly property string outName: String(out.name || "")
            readonly property var rect: root.rectForItem(out)
            readonly property bool isDragging: root.dragging && root.dragName === outName

            x: rect.x
            y: rect.y
            width: rect.w
            height: rect.h
            radius: Math.min(Theme.radiusMd, Math.min(width, height) / 4)
            color: isDragging
                ? Theme.withAlpha(Theme.accentContainer, 0.92)
                : (out.focused ? Theme.withAlpha(Theme.accentContainer, 0.65) : Theme.withAlpha(Theme.bgHigh, 0.82))
            border.width: 1
            border.color: (out.focused || isDragging)
                ? Theme.tabActiveBorder
                : Theme.withAlpha(Theme.outline, 0.9)
            opacity: isDragging ? 0.88 : 1.0
            scale: isDragging ? 1.04 : 1.0
            z: isDragging ? 3 : 0
            clip: true

            Behavior on scale {
                NumberAnimation {
                    duration: Theme.effectiveDurFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveStandard
                }
            }
            Behavior on color {
                ColorAnimation { duration: Theme.effectiveDurBase }
            }

            Column {
                anchors.centerIn: parent
                width: parent.width - 8
                spacing: 1

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: mon.outName
                    color: mon.out.focused || mon.isDragging ? Theme.accentContainerText : Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.captionStrongSize
                    font.weight: Theme.captionStrongWeight
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    visible: mon.height >= 44
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: Math.round(mon.out.w) + " × " + Math.round(mon.out.h)
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Theme.captionWeight
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.interactive
                hoverEnabled: true
                preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                onPressed: function(mouse) {
                    var p = mapToItem(root, mouse.x, mouse.y);
                    root.beginDrag(mon.outName, p.x, p.y);
                }
                onPositionChanged: function(mouse) {
                    if (!pressed || !root.dragging)
                        return;
                    var p = mapToItem(root, mouse.x, mouse.y);
                    root.updateDrag(mon.outName, p.x, p.y);
                }
                onReleased: function(mouse) {
                    if (root.dragging && root.dragName === mon.outName) {
                        var p = mapToItem(root, mouse.x, mouse.y);
                        root.updateDrag(mon.outName, p.x, p.y);
                        root.finishDrag();
                    }
                }
                onCanceled: {
                    if (root.dragging && root.dragName === mon.outName)
                        root.cancelDrag();
                }
            }
        }
    }
}
