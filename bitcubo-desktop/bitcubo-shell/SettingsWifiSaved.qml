import QtQuick
import QtQuick.Layouts
import Quickshell
import "../bitcubo-ui"

// Redes Wi-Fi salvas: mostra o MAC de cada conexão e permite configurar o
// MAC clonado (default/preserve/permanent/random/stable/stable-ssid/manual),
// autoconnect e economia de energia por perfil do NetworkManager.
Column {
    id: root

    property string expandedUuid: ""

    width: parent ? parent.width : 0
    spacing: 10

    readonly property var modeOptions: [
        { "value": "default", "label": I18n.tr("settings.wifiMacModeDefault") },
        { "value": "preserve", "label": I18n.tr("settings.wifiMacModePreserve") },
        { "value": "permanent", "label": I18n.tr("settings.wifiMacModePermanent") },
        { "value": "random", "label": I18n.tr("settings.wifiMacModeRandom") },
        { "value": "stable", "label": I18n.tr("settings.wifiMacModeStable") },
        { "value": "stable-ssid", "label": I18n.tr("settings.wifiMacModeStableSsid") },
        { "value": "manual", "label": I18n.tr("settings.wifiMacModeManual") }
    ]
    readonly property var powersaveOptions: [
        { "value": "default", "label": I18n.tr("settings.wifiPowersaveDefault") },
        { "value": "enable", "label": I18n.tr("settings.wifiPowersaveEnabled") },
        { "value": "disable", "label": I18n.tr("settings.wifiPowersaveDisabled") },
        { "value": "ignore", "label": I18n.tr("settings.wifiPowersaveIgnore") }
    ]

    function optionLabel(options, value) {
        for (var i = 0; i < options.length; i++) {
            if (String(options[i].value) === String(value))
                return String(options[i].label);
        }
        return String(value || "");
    }

    function macSummary(conn) {
        if (!conn)
            return "";
        if (conn.active === true && String(conn.effectiveMac || "").length > 0)
            return I18n.tr("settings.wifiMacSummaryInUse", conn.effectiveMac);
        if (conn.mode === "manual" && String(conn.manualMac || "").length > 0)
            return I18n.tr("settings.wifiMacSummaryManual", conn.manualMac);
        if (conn.mode === "permanent")
            return I18n.tr("settings.wifiMacSummaryPermanent", conn.effectiveMac || WifiInfo.permanentMac || "—");
        if (conn.mode === "preserve")
            return I18n.tr("settings.wifiMacSummaryPreserve", conn.effectiveMac || WifiInfo.permanentMac || "—");
        if (conn.mode === "random")
            return I18n.tr("settings.wifiMacSummaryRandom");
        if (conn.mode === "stable")
            return I18n.tr("settings.wifiMacSummaryStable");
        if (conn.mode === "stable-ssid")
            return I18n.tr("settings.wifiMacSummaryStableSsid");
        return I18n.tr("settings.wifiMacSummaryDefault");
    }

    function validMac(text) {
        return /^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}$/.test(String(text || "").trim());
    }

    Text {
        width: parent.width
        text: I18n.tr("settings.sectionWifiSaved")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionStrongWeight
        font.letterSpacing: 0.6
        font.capitalization: Font.AllUppercase
    }

    Text {
        width: parent.width
        text: I18n.tr("settings.wifiSavedDesc")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.compactSize
        font.weight: Theme.compactWeight
        wrapMode: Text.WordWrap
    }

    Text {
        visible: WifiInfo.lastError.length > 0
        width: parent.width
        text: WifiInfo.lastError
        color: Theme.error
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionStrongWeight
        wrapMode: Text.WordWrap
    }

    Text {
        visible: WifiInfo.connections.length === 0
        width: parent.width
        text: I18n.tr("settings.wifiSavedEmpty")
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionWeight
        wrapMode: Text.WordWrap
    }

    Repeater {
        model: WifiInfo.connections

        delegate: Rectangle {
            id: card
            required property var modelData
            property bool expanded: root.expandedUuid === String(modelData.uuid)
            property string editMode: String(modelData.mode || "default")
            property string manualText: String(modelData.manualMac || "")
            property string manualError: ""

            width: root.width
            height: cardCol.implicitHeight + 20
            radius: Theme.radiusLg
            color: Theme.withAlpha(Theme.bgHigh, 0.35)
            border.width: 1
            border.color: expanded
                ? Theme.withAlpha(Theme.accent, 0.6)
                : Theme.withAlpha(Theme.outline, 0.55)

            Behavior on border.color {
                ColorAnimation { duration: Theme.effectiveDurFast }
            }

            onExpandedChanged: {
                if (expanded) {
                    editMode = String(modelData.mode || "default");
                    manualText = String(modelData.manualMac || "");
                    manualError = "";
                }
            }

            function applyManual() {
                var text = String(manualText || "").trim();
                if (!root.validMac(text)) {
                    manualError = I18n.tr("settings.wifiMacInvalid");
                    return;
                }
                manualError = "";
                WifiInfo.setConnectionMac(modelData.uuid, "manual", text);
            }

            Column {
                id: cardCol
                x: 14
                y: 10
                width: parent.width - 28
                spacing: 8

                Item {
                    width: parent.width
                    height: headerRow.implicitHeight

                    RowLayout {
                        id: headerRow
                        anchors.fill: parent
                        spacing: 8

                        BitIcon {
                            name: modelData.active === true ? "wifi" : "wifi-1"
                            size: 17
                            color: modelData.active === true ? Theme.accent : Theme.textSecondary
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 2

                            Row {
                                spacing: 8

                                Text {
                                    text: String(card.modelData.ssid || card.modelData.name || "")
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.compactStrongSize
                                    font.weight: Theme.compactStrongWeight
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Text {
                                    visible: card.modelData.active === true
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: I18n.tr("controlCenter.connected")
                                    color: Theme.accent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionStrongWeight
                                }
                            }

                            Text {
                                width: parent.width
                                text: root.macSummary(card.modelData)
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        BitIcon {
                            name: "chevron-down"
                            size: 16
                            color: card.expanded ? Theme.accent : Theme.textSecondary
                            rotation: card.expanded ? 180 : 0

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
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.expandedUuid === String(card.modelData.uuid))
                                root.expandedUuid = "";
                            else
                                root.expandedUuid = String(card.modelData.uuid);
                        }
                    }
                }

                Column {
                    visible: card.expanded
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.separator
                        opacity: 0.7
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 12

                        Column {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: I18n.tr("settings.wifiClonedMac")
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                            }

                            Text {
                                width: parent.width
                                text: I18n.tr("settings.wifiClonedMacDesc")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                                wrapMode: Text.WordWrap
                            }
                        }

                        BitSelect {
                            Layout.preferredWidth: 210
                            width: 210
                            buttonHeight: 34
                            options: root.modeOptions
                            selectedValue: card.editMode
                            valueLabel: root.optionLabel(root.modeOptions, card.editMode)
                            onSelected: function(value) {
                                card.editMode = String(value);
                                card.manualError = "";
                                if (card.editMode === "manual") {
                                    if (card.manualText.length === 0)
                                        card.manualText = String(card.modelData.manualMac || "");
                                    return;
                                }
                                WifiInfo.setConnectionMac(card.modelData.uuid, card.editMode, "");
                            }
                        }
                    }

                    RowLayout {
                        visible: card.editMode === "manual"
                        width: parent.width
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: Theme.radiusSm
                            color: Theme.withAlpha(Theme.bgBase, 0.35)
                            border.width: 1
                            border.color: card.manualError.length > 0
                                ? Theme.error
                                : (manualInput.activeFocus
                                    ? Theme.accent
                                    : Theme.withAlpha(Theme.outline, 0.8))

                            TextInput {
                                id: manualInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textPrimary
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.accentOn
                                font.family: "monospace"
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                                maximumLength: 17
                                clip: true
                                text: card.manualText
                                onTextEdited: {
                                    card.manualText = text;
                                    card.manualError = "";
                                }
                                onAccepted: card.applyManual()
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                visible: manualInput.text.length === 0
                                text: "AA:BB:CC:DD:EE:FF"
                                color: Theme.textSecondary
                                font.family: "monospace"
                                font.pixelSize: Theme.compactSize
                            }
                        }

                        BitButton {
                            kind: "primary"
                            label: I18n.tr("settings.wifiMacApply")
                            buttonHeight: 34
                            enabled: root.validMac(card.manualText)
                            onClicked: card.applyManual()
                        }
                    }

                    Text {
                        visible: card.manualError.length > 0
                        width: parent.width
                        text: card.manualError
                        color: Theme.error
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        wrapMode: Text.WordWrap
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 12

                        Column {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: I18n.tr("settings.wifiAutoconnect")
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                            }

                            Text {
                                width: parent.width
                                text: I18n.tr("settings.wifiAutoconnectDesc")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                                wrapMode: Text.WordWrap
                            }
                        }

                        BitSwitch {
                            checked: card.modelData.autoconnect === true
                            onToggled: function(value) {
                                WifiInfo.setAutoconnect(card.modelData.uuid, value);
                            }
                        }
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 12

                        Column {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: I18n.tr("settings.wifiPowersave")
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                            }

                            Text {
                                width: parent.width
                                text: I18n.tr("settings.wifiPowersaveDesc")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                                wrapMode: Text.WordWrap
                            }
                        }

                        BitSelect {
                            Layout.preferredWidth: 210
                            width: 210
                            buttonHeight: 34
                            options: root.powersaveOptions
                            selectedValue: String(card.modelData.powersave || "default")
                            valueLabel: root.optionLabel(root.powersaveOptions, String(card.modelData.powersave || "default"))
                            onSelected: function(value) {
                                WifiInfo.setPowersave(card.modelData.uuid, value);
                            }
                        }
                    }

                    RowLayout {
                        visible: card.modelData.active === true
                        width: parent.width
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: I18n.tr("settings.wifiReconnectHint")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            wrapMode: Text.WordWrap
                        }

                        BitButton {
                            kind: "outline"
                            icon: "sync"
                            label: I18n.tr("settings.wifiReconnect")
                            buttonHeight: 32
                            onClicked: WifiInfo.reconnect(card.modelData.uuid)
                        }
                    }

                    Text {
                        visible: card.modelData.active !== true
                        width: parent.width
                        text: I18n.tr("settings.wifiMacApplyHint")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        font.weight: Theme.captionWeight
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }
}
