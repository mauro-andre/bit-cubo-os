import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// Toast de notificação (canto superior direito, abaixo da barra).
PanelWindow {
    id: toasts

    WlrLayershell.namespace: "bitcubo-shell-toast"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors { top: true; right: true }
    margins { top: Theme.barHeight + 6; right: 6 }
    implicitWidth: 360
    implicitHeight: toastCard.height
    color: "transparent"
    visible: Notifier.currentToast !== null
    focusable: false
    exclusionMode: ExclusionMode.Ignore

    // Blur real do compositor (ext-background-effect-v1) apenas atrás do cartão.
    BackgroundEffect.blurRegion: Region {
        item: toastCard
        radius: Theme.radiusLg
    }

    readonly property var notification: Notifier.currentToast

    onNotificationChanged: {
        if (toasts.notification) {
            toastCard.opacity = 0;
            toastCard.y = -6;
            enterAnim.restart();
        } else {
            toastCard.opacity = 0;
        }
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation {
            target: toastCard
            property: "opacity"
            from: 0
            to: 1
            duration: Theme.effectiveDurBase
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curveDecelerate
        }
        NumberAnimation {
            target: toastCard
            property: "y"
            from: -6
            to: 0
            duration: Theme.effectiveDurBase
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curveDecelerate
        }
    }

    GlassSurface {
        id: toastCard
        width: 360
        height: toastCol.implicitHeight + 20
        glassRadius: Theme.radiusLg
        tint: Theme.glassPopup
        opacity: 0
        y: 0

        HoverHandler {
            onHoveredChanged: {
                if (hovered)
                    Notifier.pauseToast();
                else
                    Notifier.resumeToast();
            }
        }

        readonly property string iconSrc: {
            var n = toasts.notification;
            if (!n)
                return "";
            var icon = n.appIcon && String(n.appIcon).length > 0 ? String(n.appIcon) : String(n.desktopEntry || "");
            if (icon.length === 0)
                return "";
            try {
                return Quickshell.iconPath(icon, true);
            } catch (err) {
                return "";
            }
        }

        readonly property string sourceName: {
            var n = toasts.notification;
            if (!n)
                return "";
            var name = String(n.appName || "").trim();
            if (name.length > 0)
                return name;
            var d = String(n.desktopEntry || "").trim();
            return d.length > 0 ? d.replace(/\.desktop$/, "") : I18n.tr("notifications.title");
        }

        Item {
            id: toastIconBox
            x: 12
            y: 12
            width: 20
            height: 20

            Image {
                id: toastIconImg
                anchors.fill: parent
                source: toastCard.iconSrc
                sourceSize.width: 40
                sourceSize.height: 40
                fillMode: Image.PreserveAspectFit
                smooth: true
                visible: toastCard.iconSrc.length > 0 && status === Image.Ready
            }

            BitIcon {
                anchors.centerIn: parent
                visible: !toastIconImg.visible
                name: "bell"
                size: 18
                color: Theme.textSecondary
            }
        }

        Column {
            id: toastCol
            x: 42
            y: 10
            width: parent.width - 42 - 12
            spacing: 3
            z: 1

            RowLayout {
                width: parent.width
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: toastCard.sourceName
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.captionSize
                    font.weight: Theme.captionWeight
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    text: Notifier.timeFor(toasts.notification)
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
                    onClicked: Notifier.dismissCurrentToast()
                }
            }

            Text {
                width: parent.width
                visible: text.length > 0
                text: toasts.notification ? String(toasts.notification.summary || "") : ""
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
                text: toasts.notification ? String(toasts.notification.body || "") : ""
                textFormat: Text.PlainText
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactSize
                font.weight: Theme.compactWeight
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Row {
                visible: toasts.notification && toasts.notification.actions && toasts.notification.actions.length > 0
                spacing: 6

                Repeater {
                    model: toasts.notification && toasts.notification.actions ? toasts.notification.actions : []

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
