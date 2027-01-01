import QtQuick
import QtQuick.Layouts

// Seletor suspenso (inline) do Bit Cubo UI.
// Mostra o valor atual num botão de vidro e expande uma lista rolável logo abaixo,
// crescendo o layout do pai (sem popup flutuante, funciona dentro de Flickables).
Item {
    id: root

    property string valueLabel: ""
    property string placeholder: "—"
    property var options: []
    property var selectedValue: undefined
    property bool expanded: false
    property int listMaxHeight: 208
    property int buttonHeight: 38

    signal selected(var value)

    readonly property real listHeight: {
        if (!root.expanded)
            return 0;
        return Math.min(root.listMaxHeight, listColumn.implicitHeight + 8);
    }

    width: 240
    implicitWidth: 240
    implicitHeight: buttonHeight + (root.expanded ? 6 + listHeight : 0)
    onVisibleChanged: {
        if (!visible)
            expanded = false;
    }

    // Fecha ao tirar o mouse do seletor/lista (sem overlay global).
    HoverHandler {
        id: rootHover
        onHoveredChanged: {
            if (!hovered && root.expanded)
                root.expanded = false;
        }
    }

    Rectangle {
        id: button
        width: parent.width
        height: root.buttonHeight
        radius: Theme.radiusMd
        color: buttonMouse.containsMouse
            ? Theme.withAlpha(Theme.bgHigh, 0.75)
            : Theme.withAlpha(Theme.bgHigh, 0.45)
        border.width: 1
        border.color: root.expanded
            ? Theme.accent
            : Theme.withAlpha(Theme.outline, 0.9)

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
        Behavior on border.color {
            ColorAnimation { duration: Theme.effectiveDurFast }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.valueLabel.length > 0 ? root.valueLabel : root.placeholder
                color: root.valueLabel.length > 0 ? Theme.textPrimary : Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactStrongSize
                font.weight: Theme.compactStrongWeight
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            BitIcon {
                name: "chevron-down"
                size: 16
                color: root.expanded ? Theme.accent : Theme.textSecondary
                rotation: root.expanded ? 180 : 0

                Behavior on rotation {
                    NumberAnimation {
                        duration: Theme.effectiveDurFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curveStandard
                    }
                }
            }
        }

        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }

    Rectangle {
        id: listBox
        visible: root.expanded
        y: root.buttonHeight + 6
        width: parent.width
        height: root.listHeight
        radius: Theme.radiusMd
        color: Theme.withAlpha(Theme.bgHigh, 0.97)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.9)
        clip: true

        Flickable {
            id: listFlick
            anchors.fill: parent
            anchors.margins: 4
            contentWidth: width
            contentHeight: listColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            interactive: contentHeight > height

            KineticScroll { flickable: listFlick }

            Column {
                id: listColumn
                width: listFlick.width

                Repeater {
                    model: root.options

                    delegate: Rectangle {
                        id: optionRow
                        readonly property var opt: (modelData && typeof modelData === "object")
                            ? modelData
                            : ({ "label": String(modelData), "value": modelData })
                        readonly property bool isSelected: String(root.selectedValue) === String(opt.value)

                        width: listColumn.width
                        height: 32
                        radius: 7
                        color: isSelected
                            ? Theme.accentContainer
                            : (rowMouse.containsMouse ? Theme.hoverBg : "transparent")

                        Behavior on color {
                            ColorAnimation { duration: Theme.effectiveDurFast }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 8
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: String(optionRow.opt.label || "")
                                color: optionRow.isSelected ? Theme.accentContainerText : Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactSize
                                font.weight: optionRow.isSelected
                                    ? Theme.compactStrongWeight
                                    : Theme.compactWeight
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            BitIcon {
                                visible: optionRow.isSelected
                                name: "check"
                                size: 15
                                color: Theme.accent
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.expanded = false;
                                root.selected(optionRow.opt.value);
                            }
                        }
                    }
                }
            }
        }
    }
}
