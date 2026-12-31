import QtQuick
import QtQuick.Layouts

// Item de menu/context menu do Bit Cubo UI.
// Linha 30, raio 7, ícone 16, atalho opcional e estado selecionado.
Item {
    id: root

    property string icon: ""
    property string iconSource: ""
    property string label: ""
    property string shortcut: ""
    property bool destructive: false
    property bool selected: false
    property bool checkable: true

    signal clicked()

    implicitWidth: 200
    implicitHeight: 30
    opacity: enabled ? 1.0 : 0.45

    Accessible.name: label

    Rectangle {
        anchors.fill: parent
        radius: Math.min(Theme.radiusSm, 7)
        color: mouse.pressed
            ? Theme.pressBg
            : (mouse.containsMouse && root.enabled
                ? Theme.hoverBg
                : (root.selected && root.checkable ? Theme.accentContainer : "transparent"))
        border.width: root.selected && root.checkable ? 1 : 0
        border.color: Theme.tabActiveBorder

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 8

        Item {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter

            Image {
                id: customIconImg
                anchors.fill: parent
                source: root.iconSource
                sourceSize.width: 32
                sourceSize.height: 32
                fillMode: Image.PreserveAspectFit
                smooth: true
                visible: root.iconSource.length > 0 && status === Image.Ready
            }

            BitIcon {
                anchors.centerIn: parent
                visible: !customIconImg.visible && root.icon.length > 0
                name: root.icon
                size: 16
                color: root.destructive
                    ? Theme.error
                    : (root.selected && root.checkable ? Theme.accentContainerText : Theme.textSecondary)
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: root.label
            color: root.destructive
                ? Theme.error
                : (root.selected && root.checkable ? Theme.accentContainerText : Theme.textPrimary)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.compactStrongSize
            font.weight: root.selected ? Theme.compactStrongWeight : Theme.compactWeight
            elide: Text.ElideRight
            maximumLineCount: 1
            wrapMode: Text.NoWrap
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            visible: root.shortcut.length > 0
            text: root.shortcut
            color: Theme.textSecondary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.captionSize
            font.weight: Theme.captionWeight
        }

        BitIcon {
            Layout.alignment: Qt.AlignVCenter
            visible: root.selected && root.checkable && root.icon.length === 0
            name: "check"
            size: 14
            color: Theme.accent
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
