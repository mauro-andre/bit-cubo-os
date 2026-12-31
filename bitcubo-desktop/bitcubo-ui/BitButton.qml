import QtQuick

// Botão textual do Bit Cubo UI.
// kind: "primary" | "tonal" | "outline" | "ghost" | "destructive"
Item {
    id: root

    property string kind: "primary"
    property string label: ""
    property string icon: ""
    property int iconSize: 18
    property int buttonHeight: Theme.buttonHeight

    signal clicked()

    readonly property bool primary: kind === "primary"
    readonly property bool tonal: kind === "tonal"
    readonly property bool outline: kind === "outline"
    readonly property bool ghost: kind === "ghost"
    readonly property bool destructive: kind === "destructive"

    readonly property color fg: !enabled
        ? Theme.textDisabled
        : primary ? Theme.accentOn
        : destructive ? Theme.error
        : tonal ? Theme.accentContainerText
        : Theme.textPrimary

    readonly property color baseBg: !enabled
        ? Theme.withAlpha(Theme.textPrimary, 0.06)
        : primary ? Theme.accent
        : destructive ? Theme.withAlpha(Theme.error, 0.14)
        : tonal ? Theme.accentContainer
        : "transparent"

    implicitWidth: row.implicitWidth + 28
    implicitHeight: buttonHeight
    opacity: enabled ? 1.0 : 0.7
    Accessible.name: label

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusMd
        color: {
            if (!root.enabled) return root.baseBg;
            if (mouse.pressed) {
                if (root.primary) return Qt.darker(Theme.accent, 1.12);
                if (root.destructive) return Theme.withAlpha(Theme.error, 0.24);
                return Theme.pressBg;
            }
            if (mouse.containsMouse) {
                if (root.primary) return Qt.lighter(Theme.accent, 1.08);
                if (root.destructive) return Theme.withAlpha(Theme.error, 0.18);
                if (root.ghost || root.outline) return Theme.hoverBg;
                return root.baseBg;
            }
            return root.baseBg;
        }
        border.width: root.outline ? 1 : 0
        border.color: Theme.outline

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.icon.length > 0 && root.label.length > 0 ? 8 : 0

        BitIcon {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: root.iconSize
            color: root.fg
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.label.length > 0
            text: root.label
            color: root.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.bodyStrongSize
            font.weight: Theme.bodyStrongWeight
            elide: Text.ElideRight
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
