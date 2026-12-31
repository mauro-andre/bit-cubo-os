import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// Central de notificações do Bit Cubo Shell (overlay à direita, abaixo da barra).
PanelWindow {
    id: center

    property bool opened: false
    property bool contentShown: false
    property real slide: 16

    WlrLayershell.namespace: "bitcubo-shell-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: center.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: center.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    // Blur real do compositor (ext-background-effect-v1) apenas atrás do cartão.
    BackgroundEffect.blurRegion: Region {
        item: panel
        radius: Theme.radiusLg
    }

    Behavior on slide {
        NumberAnimation {
            duration: Theme.effectiveDurBase
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curveStandard
        }
    }

    Timer {
        id: hideTimer
        interval: Math.max(60, Theme.effectiveDurFast)
        repeat: false
        onTriggered: {
            if (!center.contentShown)
                center.opened = false;
        }
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (center.opened)
                focusCatcher.forceActiveFocus();
        }
    }

    function open() {
        hideTimer.stop();
        center.opened = true;
        center.contentShown = false;
        center.slide = 16;
        Qt.callLater(function() {
            if (center.opened) {
                center.contentShown = true;
                center.slide = 0;
                focusTimer.restart();
            }
        });
    }

    function close() {
        if (!center.opened)
            return;
        center.contentShown = false;
        center.slide = 16;
        hideTimer.restart();
    }

    function toggle() {
        if (center.opened && center.contentShown)
            center.close();
        else
            center.open();
    }

    Item {
        id: focusCatcher
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: center.close()
    }

    // Sem scrim: a central de notificações é uma camada passiva/glanceable.
    // O MouseArea transparente só fecha ao clicar fora (como o DMS; scrim fica
    // reservado para modais como o launcher).
    MouseArea {
        anchors.fill: parent
        onClicked: center.close()
    }

    Item {
        id: panel
        width: Math.min(390, center.width - 12)
        height: {
            if (Notifier.items.length === 0)
                return 190;
            return Math.min(center.height - Theme.barHeight - 18, Math.min(540, 51 + Notifier.items.length * 104 + 8));
        }
        x: Math.round(center.width - width - 6 + center.slide)
        y: Theme.barHeight + 6
        opacity: center.contentShown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        // bloqueia cliques no cartão de chegarem ao MouseArea de "clicar fora"
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        GlassSurface {
            anchors.fill: parent
            glassRadius: Theme.radiusLg
            tint: Theme.glassPopup
        }

        Column {
            anchors.fill: parent
            spacing: 0
            z: 1

            // Cabeçalho
            Item {
                width: parent.width
                height: 51

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 8
                    spacing: 6

                    BitIcon {
                        name: "bell"
                        size: 18
                        color: Theme.textSecondary
                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.tr("notifications.title")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                        elide: Text.ElideRight
                    }

                    BitChip {
                        icon: "bell-off"
                        label: I18n.tr("notifications.dnd")
                        selected: Config.dnd
                        chipHeight: 28
                        onClicked: Config.toggleDnd()
                    }

                    IconButton {
                        visible: Notifier.items.length > 0
                        icon: "delete"
                        iconSize: 16
                        buttonSize: 28
                        destructive: true
                        accessibleName: I18n.tr("notifications.clearAll")
                        onClicked: Notifier.dismissAll()
                    }

                    IconButton {
                        icon: "close"
                        iconSize: 15
                        buttonSize: 28
                        accessibleName: I18n.tr("bar.close")
                        onClicked: center.close()
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Theme.separator
                }
            }

            // Lista
            Item {
                width: parent.width
                height: parent.height - 51

                ListView {
                    id: notifList
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    spacing: 6
                    model: Notifier.items
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: cardItem
                        width: notifList.width
                        height: cardCol.implicitHeight + 18
                        radius: Theme.radiusMd
                        color: Theme.withAlpha(Theme.bgHigh, Theme.dark ? 0.55 : 0.55)
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.outline, 0.55)

                        readonly property string iconSrc: {
                            if (!modelData)
                                return "";
                            var icon = modelData.appIcon && String(modelData.appIcon).length > 0
                                ? String(modelData.appIcon)
                                : String(modelData.desktopEntry || "");
                            if (icon.length === 0)
                                return "";
                            try {
                                return Quickshell.iconPath(icon, true);
                            } catch (err) {
                                return "";
                            }
                        }

                        readonly property string sourceName: {
                            if (!modelData)
                                return "";
                            var n = String(modelData.appName || "").trim();
                            if (n.length > 0)
                                return n;
                            var d = String(modelData.desktopEntry || "").trim();
                            if (d.length > 0)
                                return d.replace(/\.desktop$/, "");
                            return I18n.tr("notifications.title");
                        }

                        Column {
                            id: cardCol
                            x: 10
                            y: 9
                            width: parent.width - 20
                            spacing: 4

                            RowLayout {
                                width: parent.width
                                spacing: 6

                                Item {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18

                                    Image {
                                        id: notifIconImg
                                        anchors.fill: parent
                                        source: cardItem.iconSrc
                                        sourceSize.width: 36
                                        sourceSize.height: 36
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        visible: cardItem.iconSrc.length > 0 && status === Image.Ready
                                    }

                                    BitIcon {
                                        anchors.centerIn: parent
                                        visible: !notifIconImg.visible
                                        name: "bell"
                                        size: 16
                                        color: Theme.textSecondary
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: cardItem.sourceName
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Text {
                                    text: Notifier.timeFor(modelData)
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                }

                                IconButton {
                                    icon: "close"
                                    iconSize: 11
                                    buttonSize: 20
                                    iconColor: Theme.textSecondary
                                    accessibleName: I18n.tr("notifications.dismiss")
                                    onClicked: Notifier.dismiss(modelData)
                                }
                            }

                            Text {
                                width: parent.width
                                visible: text.length > 0
                                text: modelData ? String(modelData.summary || "") : ""
                                textFormat: Text.PlainText
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                visible: text.length > 0
                                text: modelData ? String(modelData.body || "") : ""
                                textFormat: Text.PlainText
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactSize
                                font.weight: Theme.compactWeight
                                wrapMode: Text.WordWrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                            }

                            Row {
                                visible: modelData && modelData.actions && modelData.actions.length > 0
                                spacing: 6

                                Repeater {
                                    model: modelData && modelData.actions ? modelData.actions : []

                                    delegate: BitChip {
                                        chipHeight: 24
                                        label: modelData.text || ""
                                        onClicked: {
                                            try {
                                                modelData.invoke();
                                            } catch (err) {}
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    visible: Notifier.items.length === 0
                    spacing: 8

                    BitIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "bell"
                        size: 28
                        color: Theme.withAlpha(Theme.textSecondary, 0.8)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: I18n.tr("notifications.empty")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodySize
                        font.weight: Theme.bodyWeight
                    }
                }
            }
        }
    }
}
