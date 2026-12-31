import QtQuick

// Botão de ícone padrão do Bit Cubo UI (alvo mínimo 32, barra usa 30).
Item {
    id: root

    property string icon: ""
    property string iconVariant: "regular"
    property int iconSize: 18
    property int buttonSize: Theme.iconButtonSize
    property color iconColor: Theme.textSecondary
    property color hoverIconColor: Theme.textPrimary
    property bool active: false
    property bool destructive: false
    property bool showBackground: true
    property string accessibleName: ""

    signal clicked()
    signal rightClicked()

    implicitWidth: buttonSize
    implicitHeight: buttonSize
    scale: mouse.pressed ? 0.92 : (mouse.containsMouse ? 1.04 : 1.0)
    Accessible.name: accessibleName.length > 0 ? accessibleName : icon

    Behavior on scale {
        NumberAnimation {
            duration: Theme.effectiveDurFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curveStandard
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Theme.radiusSm
        color: root.active
            ? (root.showBackground ? Theme.accentContainer : "transparent")
            : (mouse.pressed
                ? (root.showBackground ? Theme.pressBg : "transparent")
                : (mouse.containsMouse && root.showBackground ? Theme.hoverBg : "transparent"))
        border.width: root.active ? 1 : 0
        border.color: Theme.tabActiveBorder

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
    }

    BitIcon {
        anchors.centerIn: parent
        name: root.icon
        variant: root.iconVariant
        size: root.iconSize
        color: root.destructive && (mouse.pressed || mouse.containsMouse)
            ? Theme.error
            : (root.active
                ? Theme.accentContainerText
                : (mouse.containsMouse ? root.hoverIconColor : root.iconColor))

        Behavior on color {
            ColorAnimation {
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
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(event) {
            if (event.button === Qt.RightButton)
                root.rightClicked();
            else
                root.clicked();
        }
    }
}
