import QtQuick

// Slider contínuo/por passos do Bit Cubo UI.
// O valor exibido continua ligado à propriedade `value` do pai; durante o drag
// usamos um preview interno para resposta imediata sem quebrar bindings.
Item {
    id: root

    property real from: 0
    property real to: 1
    property real value: from
    property real stepSize: 0
    property real _dragValue: from
    property bool _dragging: false

    signal moved(real value)
    signal released()

    implicitWidth: 200
    implicitHeight: 24
    opacity: enabled ? 1.0 : 0.45
    Accessible.name: String(Math.round(root.ratio * 100)) + "%"

    readonly property real ratio: {
        var v = root._dragging ? root._dragValue : root.value;
        if (root.to === root.from)
            return 0;
        return Math.max(0, Math.min(1, (v - root.from) / (root.to - root.from)));
    }

    function valueForX(x) {
        var t = Math.max(0, Math.min(1, x / Math.max(1, width)));
        var v = root.from + (root.to - root.from) * t;
        if (root.stepSize > 0)
            v = Math.round(v / root.stepSize) * root.stepSize;
        return Math.max(root.from, Math.min(root.to, v));
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        width: parent.width
        height: 4
        radius: 2
        color: Theme.withAlpha(Theme.textSecondary, 0.25)
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        width: root.ratio * root.width
        height: 4
        radius: 2
        color: root.enabled ? Theme.accent : Theme.textSecondary
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(root.width - width, root.ratio * root.width - width / 2))
        width: 14
        height: 14
        radius: 7
        color: root.enabled ? Theme.accent : Theme.textSecondary
        border.width: 2
        border.color: Theme.bgBase
        scale: mouse.pressed ? 1.15 : (mouse.containsMouse ? 1.08 : 1.0)

        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor

        onPressed: function(m) {
            root._dragging = true;
            root._dragValue = root.valueForX(m.x);
            root.moved(root._dragValue);
        }
        onPositionChanged: function(m) {
            if (!pressed)
                return;
            root._dragValue = root.valueForX(m.x);
            root.moved(root._dragValue);
        }
        onReleased: {
            root._dragging = false;
            root.released();
        }
        onCanceled: {
            root._dragging = false;
            root.released();
        }
    }
}
