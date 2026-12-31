import QtQuick

// Interruptor on/off do Bit Cubo UI.
Item {
    id: root

    property bool checked: false

    signal toggled(bool value)

    implicitWidth: 38
    implicitHeight: 22
    opacity: enabled ? 1.0 : 0.5
    Accessible.name: checked ? "On" : "Off"

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Theme.accent : Theme.bgHighest
        border.width: 1
        border.color: root.checked ? Qt.lighter(Theme.accent, 1.1) : Theme.outline

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
    }

    Rectangle {
        width: 16
        height: 16
        radius: 8
        y: 3
        x: root.checked ? root.width - width - 3 : 3
        color: root.checked ? Theme.accentOn : Theme.textPrimary

        Behavior on x {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.checked = !root.checked;
            root.toggled(root.checked);
        }
    }
}
