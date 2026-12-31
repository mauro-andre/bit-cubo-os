import QtQuick

// Chip selecionável/alternável (pilula). Ex.: chips de ação pós-atualização.
Item {
    id: root

    property string label: ""
    property string icon: ""
    property bool selected: false
    property int chipHeight: 30

    signal clicked()

    implicitWidth: content.implicitWidth + 24
    implicitHeight: chipHeight
    opacity: enabled ? 1.0 : 0.6
    Accessible.name: label

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.selected
            ? (mouse.containsMouse && root.enabled ? Qt.lighter(Theme.accentContainer, 1.1) : Theme.accentContainer)
            : (mouse.containsMouse && root.enabled ? Theme.hoverBg : "transparent")
        border.width: 1
        border.color: root.selected ? Theme.tabActiveBorder : Theme.outline

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: root.icon.length > 0 && root.label.length > 0 ? 6 : 0

        BitIcon {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: 16
            color: root.selected ? Theme.accent : Theme.textSecondary
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.label.length > 0
            text: root.label
            color: root.selected ? Theme.accentContainerText : Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.compactStrongSize
            font.weight: Theme.compactStrongWeight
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
