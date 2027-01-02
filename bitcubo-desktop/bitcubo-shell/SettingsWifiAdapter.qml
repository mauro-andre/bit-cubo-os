import QtQuick
import QtQuick.Layouts
import Quickshell
import "../bitcubo-ui"

// Cartão do adaptador Wi-Fi: MAC original (permanente) com botão de copiar e
// MAC atualmente em uso (pode diferir por causa do MAC aleatório por conexão).
Rectangle {
    id: root

    property bool copied: false

    width: parent ? parent.width : 0
    height: adapterCol.implicitHeight + 24
    radius: Theme.radiusLg
    color: Theme.withAlpha(Theme.bgHigh, 0.35)
    border.width: 1
    border.color: Theme.withAlpha(Theme.outline, 0.55)
    visible: WifiInfo.available || WifiInfo.permanentMac.length > 0

    Timer {
        id: copiedTimer
        interval: 1600
        repeat: false
        onTriggered: root.copied = false
    }

    function copyMac() {
        var mac = WifiInfo.permanentMac;
        if (mac.length === 0)
            return;
        Quickshell.execDetached([
            "sh", "-c", "printf %s \"$1\" | wl-copy", "sh", mac
        ]);
        root.copied = true;
        copiedTimer.restart();
    }

    Column {
        id: adapterCol
        x: 14
        y: 12
        width: parent.width - 28
        spacing: 8

        RowLayout {
            width: parent.width
            spacing: 10

            BitIcon {
                name: "wifi"
                size: 18
                color: Theme.accent
            }

            Column {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: I18n.tr("settings.wifiAdapterMac")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.bodyStrongSize
                    font.weight: Theme.bodyStrongWeight
                }

                Text {
                    width: parent.width
                    text: WifiInfo.available
                        ? (I18n.tr("settings.wifiAdapterDesc")
                            + (WifiInfo.ifaceName.length > 0 ? " · " + WifiInfo.ifaceName : "")
                            + (WifiInfo.product.length > 0 ? " · " + WifiInfo.product : ""))
                        : I18n.tr("settings.wifiUnavailable")
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.captionSize
                    font.weight: Theme.captionWeight
                    wrapMode: Text.WordWrap
                }
            }
        }

        RowLayout {
            visible: WifiInfo.permanentMac.length > 0
            width: parent.width
            spacing: 8

            Text {
                text: I18n.tr("settings.wifiOriginalMac")
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.captionSize
                font.weight: Theme.captionStrongWeight
            }

            Rectangle {
                Layout.fillWidth: true
                height: 32
                radius: Theme.radiusSm
                color: Theme.withAlpha(Theme.bgBase, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.65)

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: WifiInfo.permanentMac
                    color: Theme.textPrimary
                    font.family: "monospace"
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                    font.letterSpacing: 0.6
                }
            }

            IconButton {
                icon: root.copied ? "check" : "copy"
                iconSize: 16
                buttonSize: 32
                showBackground: true
                iconColor: root.copied ? Theme.accent : Theme.textSecondary
                hoverIconColor: root.copied ? Theme.accent : Theme.textPrimary
                accessibleName: I18n.tr("settings.wifiCopyMac")
                onClicked: root.copyMac()
            }
        }

        RowLayout {
            visible: WifiInfo.currentMac.length > 0
                && WifiInfo.currentMac !== WifiInfo.permanentMac
            width: parent.width
            spacing: 8

            Text {
                text: I18n.tr("settings.wifiCurrentMac")
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.captionSize
                font.weight: Theme.captionStrongWeight
            }

            Text {
                text: WifiInfo.currentMac
                color: Theme.accent
                font.family: "monospace"
                font.pixelSize: Theme.compactSize
                font.weight: Theme.compactStrongWeight
                font.letterSpacing: 0.4
            }
        }

        Text {
            visible: WifiInfo.lastError.length > 0
            width: parent.width
            text: WifiInfo.lastError
            color: Theme.error
            font.family: Theme.fontFamily
            font.pixelSize: Theme.captionSize
            wrapMode: Text.WordWrap
        }
    }
}
