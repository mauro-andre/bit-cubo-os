import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.UPower
import "../bitcubo-ui"

// Central de controle do Bit Cubo Shell: toggles rápidos (Wi-Fi, Bluetooth,
// Não perturbar, tema), áudio (PipeWire), rede (NetworkManager), brilho
// (brightnessctl/backlight) e bateria (UPower). Painel glanceável, sem scrim.
PanelWindow {
    id: cc

    property bool opened: false
    property bool contentShown: false
    property real slide: 16

    property bool brightnessAvailable: false
    property int brightnessPercent: 50
    property int pendingBrightness: -1

    // Wi-Fi: rede aguardando senha (quando desconhecida e protegida)
    property var wifiPromptTarget: null
    property string wifiPassword: ""
    // Seção expandida no painel: "" | "wifi" | "bluetooth".
    // Wi-Fi/Bluetooth só escaneiam enquanto a respectiva seção está aberta.
    property string expandedSection: ""

    // Perfis de energia (power-profiles-daemon)
    property bool powerProfilesAvailable: false

    signal settingsRequested()
    signal updatesRequested()
    signal sessionMenuRequested()

    readonly property string updateSummary: {
        if (Updates.applying) {
            var pct = !Updates.progressIndeterminate ? " · " + Math.round(Updates.progress) + "%" : "";
            return (Updates.stageText.length > 0 ? Updates.stageText : I18n.tr("updates.updating")) + pct;
        }
        if (Updates.failed && Updates.errorText.length > 0)
            return Updates.errorText;
        if (Updates.readyToApply) {
            return Updates.staged
                ? I18n.tr("updates.stagedReady", Updates.stagedVersion)
                : I18n.tr("updates.updateReady");
        }
        if (Updates.checked) {
            if (Updates.updateAvailable)
                return I18n.tr("updates.available", Updates.latestVersion);
            return I18n.tr("updates.latest");
        }
        return I18n.tr("updates.idleShort");
    }
    readonly property color updateSummaryColor: {
        if (Updates.applying)
            return Theme.accent;
        if (Updates.failed && Updates.errorText.length > 0)
            return Theme.error;
        if (Updates.readyToApply || Updates.updateAvailable)
            return Theme.gold;
        if (Updates.checked)
            return Theme.success;
        return Theme.textSecondary;
    }

    readonly property string keepAwakeSubtitle: {
        if (!SystemStatus.keepAwake)
            return I18n.tr("controlCenter.off");
        if (SystemStatus.keepAwakeMinutes <= 0)
            return I18n.tr("controlCenter.keepAwakeOn");
        var sec = Math.max(1, SystemStatus.keepAwakeRemainingSec || SystemStatus.keepAwakeMinutes * 60);
        var txt = "";
        if (sec >= 3600) {
            var h = Math.floor(sec / 3600);
            var m = Math.ceil((sec % 3600) / 60);
            txt = h + " h" + (m > 0 ? " " + m + " min" : "");
        } else {
            txt = Math.max(1, Math.ceil(sec / 60)) + " min";
        }
        return I18n.tr("controlCenter.keepAwakeRemaining", txt);
    }

    WlrLayershell.namespace: "bitcubo-shell-control-center"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: cc.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: cc.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    // Blur real do compositor (ext-background-effect-v1) apenas atrás do cartão.
    BackgroundEffect.blurRegion: Region {
        item: panel
        radius: Theme.radiusLg
    }

    // Estado compartilhado (SystemStatus): áudio, Bluetooth, rede, bateria.

    Process {
        id: powerProfilesDetect
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = String(text || "").trim();
                cc.powerProfilesAvailable = raw.length > 0;
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0)
                cc.powerProfilesAvailable = false;
        }
    }

    Component.onCompleted: {
        if (!powerProfilesDetect.running)
            powerProfilesDetect.running = true;
    }

    Process {
        id: brightnessGet
        command: [
            "sh", "-c",
            "brightnessctl -m 2>/dev/null | awk -F, '$2==\"backlight\" {print $0; exit}'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = String(text || "").trim();
                if (raw.length === 0) {
                    cc.brightnessAvailable = false;
                    return;
                }
                var parts = raw.split(",");
                if (parts.length < 5) {
                    cc.brightnessAvailable = false;
                    return;
                }
                var pct = parseInt(String(parts[4]).replace("%", ""), 10);
                if (!isFinite(pct)) {
                    cc.brightnessAvailable = false;
                    return;
                }
                cc.brightnessAvailable = true;
                cc.brightnessPercent = Math.max(0, Math.min(100, pct));
            }
        }
    }

    Timer {
        id: brightnessTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (cc.pendingBrightness >= 0) {
                Quickshell.execDetached(["brightnessctl", "set", String(cc.pendingBrightness) + "%"]);
                cc.pendingBrightness = -1;
            }
        }
    }

    Timer {
        id: hideTimer
        interval: Math.max(60, Theme.effectiveDurFast)
        repeat: false
        onTriggered: {
            if (!cc.contentShown)
                cc.opened = false;
        }
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (cc.opened)
                focusCatcher.forceActiveFocus();
        }
    }

    Behavior on slide {
        NumberAnimation {
            duration: Theme.effectiveDurBase
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curveStandard
        }
    }

    function refreshBrightness() {
        if (!brightnessGet.running)
            brightnessGet.running = true;
    }

    function setBrightness(percent) {
        var v = Math.max(0, Math.min(100, Math.round(percent)));
        cc.brightnessPercent = v;
        cc.pendingBrightness = v;
        brightnessTimer.restart();
    }

    function connectNetwork(network) {
        if (!network || network.stateChanging === true || network.connected === true)
            return;
        if (SystemStatus.wifiNeedsPassword(network)) {
            cc.wifiPromptTarget = network;
            cc.wifiPassword = "";
            Qt.callLater(function() {
                if (wifiPasswordInput)
                    wifiPasswordInput.forceActiveFocus();
            });
            return;
        }
        SystemStatus.connectWifi(network, "");
    }

    function cancelWifiPrompt() {
        cc.wifiPromptTarget = null;
        cc.wifiPassword = "";
        focusCatcher.forceActiveFocus();
    }

    function submitWifiPassword() {
        var target = cc.wifiPromptTarget;
        var psk = cc.wifiPassword;
        cc.wifiPromptTarget = null;
        cc.wifiPassword = "";
        if (target && psk.length > 0)
            SystemStatus.connectWifi(target, psk);
    }

    function syncNetworkScanning() {
        var wifiOn = cc.opened && cc.expandedSection === "wifi"
            && SystemStatus.wifiAvailable && SystemStatus.wifiEnabled;
        var btOn = cc.opened && cc.expandedSection === "bluetooth"
            && SystemStatus.btAvailable && SystemStatus.btEnabled;
        SystemStatus.scanWifi(wifiOn);
        SystemStatus.scanBluetooth(btOn);
    }

    function toggleSection(section) {
        var sec = String(section || "");
        if (cc.expandedSection === sec) {
            cc.expandedSection = "";
            if (sec === "wifi")
                cc.cancelWifiPrompt();
        } else {
            cc.expandedSection = sec;
            if (sec === "bluetooth")
                cc.cancelWifiPrompt();
        }
        cc.syncNetworkScanning();
    }

    function open() {
        hideTimer.stop();
        cc.opened = true;
        cc.contentShown = false;
        cc.slide = 16;
        cc.expandedSection = "";
        cc.wifiPromptTarget = null;
        cc.wifiPassword = "";
        cc.syncNetworkScanning();
        cc.refreshBrightness();
        Updates.refreshStatus();
        if (!powerProfilesDetect.running)
            powerProfilesDetect.running = true;
        Qt.callLater(function() {
            if (cc.opened) {
                cc.contentShown = true;
                cc.slide = 0;
                focusTimer.restart();
            }
        });
    }

    function close() {
        if (!cc.opened)
            return;
        cc.expandedSection = "";
        cc.wifiPromptTarget = null;
        cc.wifiPassword = "";
        cc.syncNetworkScanning();
        cc.contentShown = false;
        cc.slide = 16;
        hideTimer.restart();
    }

    function toggle() {
        if (cc.opened && cc.contentShown)
            cc.close();
        else
            cc.open();
    }

    Item {
        id: focusCatcher
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: cc.close()
    }

    // Sem scrim: painel glanceável; MouseArea transparente fecha ao clicar fora.
    MouseArea {
        anchors.fill: parent
        onClicked: cc.close()
    }

    Item {
        id: panel
        width: Math.min(400, cc.width - 12)
        height: Math.min(cc.height - Theme.barHeight - 20, bodyColumn.implicitHeight + 20)
        x: Math.round(cc.width - width - 6 + cc.slide)
        y: Theme.barHeight + 6
        opacity: cc.contentShown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        GlassSurface {
            anchors.fill: parent
            glassRadius: Theme.radiusLg
            tint: Theme.glassPopup
        }

        Flickable {
            id: ccFlick
            anchors.fill: parent
            anchors.margins: 10
            contentWidth: width
            contentHeight: bodyColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            z: 1

            KineticScroll { flickable: ccFlick }

        Column {
            id: bodyColumn
            width: ccFlick.width
            spacing: 10

            // Cabeçalho
            RowLayout {
                width: parent.width
                height: 32
                spacing: 6

                BitIcon {
                    name: "options"
                    size: 18
                    color: Theme.textSecondary
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("controlCenter.title")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.bodyStrongSize
                    font.weight: Theme.bodyStrongWeight
                    elide: Text.ElideRight
                }

                IconButton {
                    icon: "power"
                    iconSize: 16
                    buttonSize: 28
                    accessibleName: I18n.tr("session.title")
                    onClicked: {
                        cc.close();
                        cc.sessionMenuRequested();
                    }
                }

                IconButton {
                    icon: "settings"
                    iconSize: 16
                    buttonSize: 28
                    accessibleName: I18n.tr("controlCenter.settings")
                    onClicked: {
                        cc.close();
                        cc.settingsRequested();
                    }
                }

                IconButton {
                    icon: "close"
                    iconSize: 15
                    buttonSize: 28
                    accessibleName: I18n.tr("bar.close")
                    onClicked: cc.close()
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.separator
                opacity: 0.9
            }

            // Toggles rápidos
            GridLayout {
                width: parent.width
                columns: 2
                columnSpacing: 8
                rowSpacing: 8

                ToggleTile {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    icon: !SystemStatus.wifiEnabled
                        ? "wifi-off"
                        : (SystemStatus.connectedWifi ? SystemStatus.connectedWifiIcon : "wifi")
                    label: I18n.tr("controlCenter.wifi")
                    subtitle: !SystemStatus.wifiAvailable
                        ? I18n.tr("controlCenter.noWifi")
                        : (SystemStatus.wifiEnabled
                            ? (SystemStatus.netSummary.wifiName.length > 0 ? SystemStatus.netSummary.wifiName : I18n.tr("controlCenter.on"))
                            : I18n.tr("controlCenter.off"))
                    active: SystemStatus.wifiEnabled
                    tileEnabled: SystemStatus.wifiAvailable
                    onClicked: {
                        var willBeOn = !SystemStatus.wifiEnabled;
                        SystemStatus.toggleWifi();
                        if (!willBeOn && cc.expandedSection === "wifi") {
                            cc.expandedSection = "";
                            cc.cancelWifiPrompt();
                        }
                        cc.syncNetworkScanning();
                    }
                }

                ToggleTile {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    icon: SystemStatus.btEnabled ? "bluetooth" : "bluetooth-off"
                    label: I18n.tr("controlCenter.bluetooth")
                    subtitle: !SystemStatus.btAvailable
                        ? I18n.tr("controlCenter.noBluetooth")
                        : (SystemStatus.btEnabled ? I18n.tr("controlCenter.on") : I18n.tr("controlCenter.off"))
                    active: SystemStatus.btEnabled
                    tileEnabled: SystemStatus.btAvailable
                    onClicked: {
                        var willBeOn = !SystemStatus.btEnabled;
                        SystemStatus.toggleBluetooth();
                        if (!willBeOn && cc.expandedSection === "bluetooth")
                            cc.expandedSection = "";
                        cc.syncNetworkScanning();
                    }
                }

                ToggleTile {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    icon: Config.dnd ? "bell-off" : "bell"
                    label: I18n.tr("notifications.dnd")
                    subtitle: Config.dnd ? I18n.tr("controlCenter.on") : I18n.tr("controlCenter.off")
                    active: Config.dnd
                    onClicked: Config.toggleDnd()
                }

                ToggleTile {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    icon: Config.theme === "light" ? "sun" : "moon"
                    label: I18n.tr("controlCenter.theme")
                    subtitle: Config.theme === "light" ? I18n.tr("controlCenter.light") : I18n.tr("controlCenter.dark")
                    active: Config.theme === "light"
                    onClicked: Config.toggleTheme()
                }

                ToggleTile {
                    Layout.fillWidth: true
                    Layout.columnSpan: 2
                    Layout.preferredHeight: 64
                    icon: "eye"
                    iconVariant: SystemStatus.keepAwake ? "filled" : "regular"
                    label: I18n.tr("controlCenter.keepAwake")
                    subtitle: cc.keepAwakeSubtitle
                    active: SystemStatus.keepAwake
                    onClicked: SystemStatus.toggleKeepAwake()
                }

                Row {
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    visible: SystemStatus.keepAwake
                    spacing: 6

                    BitChip {
                        label: "15 min"
                        selected: SystemStatus.keepAwakeMinutes === 15
                        chipHeight: 28
                        onClicked: SystemStatus.setKeepAwakeMinutes(15)
                    }

                    BitChip {
                        label: "30 min"
                        selected: SystemStatus.keepAwakeMinutes === 30
                        chipHeight: 28
                        onClicked: SystemStatus.setKeepAwakeMinutes(30)
                    }

                    BitChip {
                        label: "1 h"
                        selected: SystemStatus.keepAwakeMinutes === 60
                        chipHeight: 28
                        onClicked: SystemStatus.setKeepAwakeMinutes(60)
                    }

                    BitChip {
                        label: "2 h"
                        selected: SystemStatus.keepAwakeMinutes === 120
                        chipHeight: 28
                        onClicked: SystemStatus.setKeepAwakeMinutes(120)
                    }

                    BitChip {
                        label: I18n.tr("controlCenter.keepAwakeNoLimit")
                        selected: SystemStatus.keepAwake && SystemStatus.keepAwakeMinutes === 0
                        chipHeight: 28
                        onClicked: SystemStatus.setKeepAwakeMinutes(0)
                    }
                }
            }

            // Áudio
            Rectangle {
                width: parent.width
                height: audioCol.implicitHeight + 20
                radius: Theme.radiusMd
                color: Theme.withAlpha(Theme.bgHigh, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.5)

                Column {
                    id: audioCol
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 6

                    RowLayout {
                        width: parent.width
                        spacing: 8

                        IconButton {
                            icon: SystemStatus.audioMuted ? "speaker-mute" : "speaker"
                            iconSize: 16
                            buttonSize: 26
                            enabled: SystemStatus.hasAudio
                            iconColor: SystemStatus.hasAudio ? Theme.textPrimary : Theme.textSecondary
                            accessibleName: SystemStatus.audioMuted ? I18n.tr("controlCenter.unmute") : I18n.tr("controlCenter.mute")
                            onClicked: SystemStatus.toggleMute()
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: SystemStatus.hasAudio
                                    ? (String(SystemStatus.audioSink.description || SystemStatus.audioSink.nickname || SystemStatus.audioSink.name || "").length > 0
                                        ? String(SystemStatus.audioSink.description || SystemStatus.audioSink.nickname || SystemStatus.audioSink.name)
                                        : I18n.tr("controlCenter.audio"))
                                    : I18n.tr("controlCenter.noAudio")
                                color: SystemStatus.hasAudio ? Theme.textPrimary : Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                width: parent.width
                            }

                            Text {
                                text: I18n.tr("controlCenter.audio")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                            }
                        }

                        Text {
                            text: SystemStatus.hasAudio ? String(SystemStatus.volumePercent) + "%" : "--"
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionStrongWeight
                        }
                    }

                    BitSlider {
                        width: parent.width
                        from: 0
                        to: 1
                        stepSize: 0.01
                        enabled: SystemStatus.hasAudio
                        value: SystemStatus.hasAudio ? Number(SystemStatus.audio.volume || 0) : 0
                        onMoved: function(v) {
                            SystemStatus.setVolume(v);
                        }
                    }
                }
            }

            // Rede (resumo da conexão atual)
            Rectangle {
                width: parent.width
                height: netCol.implicitHeight + 20
                radius: Theme.radiusMd
                color: Theme.withAlpha(Theme.bgHigh, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.5)

                RowLayout {
                    id: netCol
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 10

                    BitIcon {
                        name: SystemStatus.netSummary.connected
                            ? (SystemStatus.netSummary.type === "wifi" ? SystemStatus.connectedWifiIcon : "cable")
                            : (SystemStatus.wifiAvailable ? "wifi-off" : "cable")
                        size: 18
                        color: SystemStatus.netSummary.connected ? Theme.accent : Theme.textSecondary
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            width: parent.width
                            text: SystemStatus.netSummary.connected ? SystemStatus.netSummary.name : I18n.tr("controlCenter.disconnected")
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Text {
                            width: parent.width
                            text: {
                                var detail = I18n.tr("controlCenter.network");
                                if (SystemStatus.netSummary.type === "wifi")
                                    detail = I18n.tr("controlCenter.wifiNetwork");
                                else if (SystemStatus.netSummary.type === "wired")
                                    detail = I18n.tr("controlCenter.wiredNetwork");
                                return detail + " · " + (SystemStatus.netSummary.connected ? I18n.tr("controlCenter.connected") : I18n.tr("controlCenter.disconnected"));
                            }
                            color: SystemStatus.netSummary.connected ? Theme.textSecondary : Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }

                    Rectangle {
                        visible: SystemStatus.netSummary.connected
                        width: 8
                        height: 8
                        radius: 4
                        color: Theme.accent
                    }
                }
            }

            // Redes Wi-Fi (lista + senha)
            Rectangle {
                visible: SystemStatus.wifiAvailable && SystemStatus.wifiEnabled
                width: parent.width
                height: wifiCol.implicitHeight + 20
                radius: Theme.radiusMd
                color: Theme.withAlpha(Theme.bgHigh, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.5)

                Column {
                    id: wifiCol
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 6

                    Rectangle {
                        width: parent.width
                        height: 30
                        radius: 7
                        color: wifiHeaderMouse.containsMouse ? Theme.hoverBg : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 2
                            anchors.rightMargin: 2
                            spacing: 8

                            BitIcon {
                                name: SystemStatus.connectedWifi ? SystemStatus.connectedWifiIcon : "wifi"
                                size: 16
                                color: SystemStatus.netSummary.type === "wifi" && SystemStatus.netSummary.connected
                                    ? Theme.accent
                                    : Theme.textPrimary
                            }

                            Text {
                                Layout.fillWidth: true
                                text: I18n.tr("controlCenter.wifiNetworks")
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                            }

                            Text {
                                visible: cc.expandedSection === "wifi"
                                    && SystemStatus.wifiDevice
                                    && SystemStatus.wifiDevice.scannerEnabled === true
                                text: I18n.tr("controlCenter.scanning")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                            }

                            BitIcon {
                                name: "chevron-down"
                                size: 14
                                color: Theme.textSecondary
                                rotation: cc.expandedSection === "wifi" ? 180 : 0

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
                            id: wifiHeaderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cc.toggleSection("wifi")
                        }
                    }

                    // Prompt de senha para rede desconhecida/protegida
                    Column {
                        visible: cc.expandedSection === "wifi" && cc.wifiPromptTarget !== null
                        width: parent.width
                        spacing: 6

                        Text {
                            width: parent.width
                            text: I18n.tr("controlCenter.connectTo", cc.wifiPromptTarget ? String(cc.wifiPromptTarget.name || "") : "")
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            width: parent.width
                            height: 34
                            radius: Theme.radiusSm
                            color: Theme.withAlpha(Theme.bgBase, 0.35)
                            border.width: 1
                            border.color: wifiPasswordInput.activeFocus
                                ? Theme.accent
                                : Theme.withAlpha(Theme.outline, 0.8)

                            TextInput {
                                id: wifiPasswordInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                color: Theme.textPrimary
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.accentOn
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                                clip: true
                                onTextEdited: cc.wifiPassword = text
                                onAccepted: cc.submitWifiPassword()
                                Keys.onEscapePressed: function(event) {
                                    cc.cancelWifiPrompt();
                                    event.accepted = true;
                                }
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                visible: wifiPasswordInput.text.length === 0
                                text: I18n.tr("controlCenter.password")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactSize
                                font.weight: Theme.compactWeight
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            spacing: 6

                            BitButton {
                                kind: "outline"
                                label: I18n.tr("controlCenter.cancel")
                                buttonHeight: 30
                                onClicked: cc.cancelWifiPrompt()
                            }

                            BitButton {
                                kind: "primary"
                                label: I18n.tr("controlCenter.connect")
                                buttonHeight: 30
                                enabled: cc.wifiPassword.length > 0
                                onClicked: cc.submitWifiPassword()
                            }
                        }
                    }

                    // Lista de redes disponíveis
                    Item {
                        visible: cc.expandedSection === "wifi" && cc.wifiPromptTarget === null
                        width: parent.width
                        height: {
                            var n = SystemStatus.wifiNetworks.length;
                            if (n === 0)
                                return 28;
                            return Math.min(136, n * 34);
                        }

                        ListView {
                            id: wifiList
                            anchors.fill: parent
                            clip: true
                            model: SystemStatus.wifiNetworks
                            spacing: 0
                            boundsBehavior: Flickable.StopAtBounds
                            KineticScroll { flickable: wifiList }

                            delegate: Rectangle {
                                width: wifiList.width
                                height: 34
                                radius: 7
                                color: wifiMouse.containsMouse ? Theme.hoverBg : "transparent"

                                Behavior on color { ColorAnimation { duration: Theme.effectiveDurFast } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    BitIcon {
                                        name: SystemStatus.wifiIconFor(modelData ? modelData.signalStrength : 0)
                                        size: 16
                                        color: modelData.connected === true
                                            ? Theme.accent
                                            : (modelData.stateChanging === true ? Theme.gold : Theme.textSecondary)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData ? String(modelData.name || "") : ""
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactSize
                                        font.weight: modelData && modelData.connected === true
                                            ? Theme.compactStrongWeight
                                            : Theme.compactWeight
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Text {
                                        visible: modelData && modelData.connected === true
                                        text: I18n.tr("controlCenter.connected")
                                        color: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionStrongWeight
                                    }

                                    Text {
                                        visible: modelData && modelData.stateChanging === true
                                        text: I18n.tr("controlCenter.connecting")
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionWeight
                                    }

                                    BitIcon {
                                        visible: modelData && modelData.stateChanging !== true
                                            && modelData.connected !== true
                                            && SystemStatus.wifiNeedsPassword(modelData)
                                        name: "lock"
                                        size: 13
                                        color: Theme.textSecondary
                                    }
                                }

                                MouseArea {
                                    id: wifiMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: cc.connectNetwork(modelData)
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: SystemStatus.wifiNetworks.length === 0
                            text: I18n.tr("controlCenter.noNetworks")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                        }
                    }
                }
            }

            // Dispositivos Bluetooth (lista + pareamento)
            Rectangle {
                visible: SystemStatus.btAvailable && SystemStatus.btEnabled
                width: parent.width
                height: btCol.implicitHeight + 20
                radius: Theme.radiusMd
                color: Theme.withAlpha(Theme.bgHigh, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.5)

                Column {
                    id: btCol
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 6

                    Rectangle {
                        width: parent.width
                        height: 30
                        radius: 7
                        color: btHeaderMouse.containsMouse ? Theme.hoverBg : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 2
                            anchors.rightMargin: 2
                            spacing: 8

                            BitIcon {
                                name: "bluetooth"
                                size: 16
                                color: Theme.textPrimary
                            }

                            Text {
                                Layout.fillWidth: true
                                text: I18n.tr("controlCenter.bluetoothDevices")
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactStrongSize
                                font.weight: Theme.compactStrongWeight
                            }

                            Text {
                                visible: cc.expandedSection === "bluetooth"
                                    && SystemStatus.btAvailable && SystemStatus.btAdapter
                                    && SystemStatus.btAdapter.discovering === true
                                text: I18n.tr("controlCenter.scanning")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                            }

                            BitIcon {
                                name: "chevron-down"
                                size: 14
                                color: Theme.textSecondary
                                rotation: cc.expandedSection === "bluetooth" ? 180 : 0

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
                            id: btHeaderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cc.toggleSection("bluetooth")
                        }
                    }

                    Item {
                        visible: cc.expandedSection === "bluetooth"
                        width: parent.width
                        height: {
                            var n = SystemStatus.btDevices.length;
                            if (n === 0)
                                return 28;
                            return Math.min(136, n * 34);
                        }

                        ListView {
                            id: btList
                            anchors.fill: parent
                            clip: true
                            model: SystemStatus.btDevices
                            spacing: 0
                            boundsBehavior: Flickable.StopAtBounds
                            KineticScroll { flickable: btList }

                            delegate: Rectangle {
                                width: btList.width
                                height: 34
                                radius: 7
                                color: btMouse.containsMouse ? Theme.hoverBg : "transparent"

                                Behavior on color { ColorAnimation { duration: Theme.effectiveDurFast } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    BitIcon {
                                        name: "bluetooth"
                                        size: 16
                                        color: modelData.connected === true
                                            ? Theme.accent
                                            : (modelData.pairing === true ? Theme.gold : Theme.textSecondary)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData
                                            ? String(modelData.name || modelData.deviceName || modelData.address || "")
                                            : ""
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactSize
                                        font.weight: modelData && modelData.connected === true
                                            ? Theme.compactStrongWeight
                                            : Theme.compactWeight
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Text {
                                        visible: modelData && modelData.pairing === true
                                        text: I18n.tr("controlCenter.pairing")
                                        color: Theme.gold
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionStrongWeight
                                    }

                                    Text {
                                        visible: modelData && modelData.pairing !== true && modelData.connected === true
                                        text: I18n.tr("controlCenter.deviceConnected")
                                        color: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionStrongWeight
                                    }

                                    Text {
                                        visible: modelData && modelData.pairing !== true && modelData.connected !== true
                                            && (modelData.paired === true || modelData.bonded === true)
                                        text: I18n.tr("controlCenter.paired")
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionWeight
                                    }
                                }

                                MouseArea {
                                    id: btMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: SystemStatus.activateBluetoothDevice(modelData)
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: SystemStatus.btDevices.length === 0
                            text: I18n.tr("controlCenter.noDevices")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                        }
                    }
                }
            }

            // Brilho (somente quando há backlight)
            Rectangle {
                visible: cc.brightnessAvailable
                width: parent.width
                height: brightnessCol.implicitHeight + 20
                radius: Theme.radiusMd
                color: Theme.withAlpha(Theme.bgHigh, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.5)

                Column {
                    id: brightnessCol
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 6

                    RowLayout {
                        width: parent.width
                        spacing: 8

                        BitIcon {
                            name: "brightness"
                            size: 16
                            color: Theme.textPrimary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: I18n.tr("controlCenter.brightness")
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                        }

                        Text {
                            text: String(cc.brightnessPercent) + "%"
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionStrongWeight
                        }
                    }

                    BitSlider {
                        width: parent.width
                        from: 0
                        to: 100
                        stepSize: 1
                        value: cc.brightnessPercent
                        onMoved: function(v) {
                            cc.setBrightness(v);
                        }
                    }
                }
            }

            // Perfil de energia (power-profiles-daemon)
            Rectangle {
                visible: cc.powerProfilesAvailable
                width: parent.width
                height: powerCol.implicitHeight + 20
                radius: Theme.radiusMd
                color: Theme.withAlpha(Theme.bgHigh, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.5)

                Column {
                    id: powerCol
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 8

                    RowLayout {
                        width: parent.width
                        spacing: 8

                        BitIcon {
                            name: "battery-charge"
                            size: 16
                            color: Theme.textPrimary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: I18n.tr("controlCenter.powerProfile")
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                        }
                    }

                    Row {
                        spacing: 6

                        BitChip {
                            visible: PowerProfiles.hasPerformanceProfile === true
                            label: I18n.tr("controlCenter.performance")
                            selected: PowerProfiles.profile === PowerProfile.Performance
                            chipHeight: 28
                            onClicked: PowerProfiles.profile = PowerProfile.Performance
                        }

                        BitChip {
                            label: I18n.tr("controlCenter.balanced")
                            selected: PowerProfiles.profile === PowerProfile.Balanced
                            chipHeight: 28
                            onClicked: PowerProfiles.profile = PowerProfile.Balanced
                        }

                        BitChip {
                            label: I18n.tr("controlCenter.powerSaver")
                            selected: PowerProfiles.profile === PowerProfile.PowerSaver
                            chipHeight: 28
                            onClicked: PowerProfiles.profile = PowerProfile.PowerSaver
                        }
                    }
                }
            }

            // Bateria (somente em laptop com bateria)
            Rectangle {
                visible: SystemStatus.batteryVisible
                width: parent.width
                height: batteryRow.implicitHeight + 20
                radius: Theme.radiusMd
                color: Theme.withAlpha(Theme.bgHigh, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.5)

                RowLayout {
                    id: batteryRow
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 10

                    BitIcon {
                        name: SystemStatus.batteryCharging ? "battery-charge" : "battery"
                        size: 18
                        color: SystemStatus.batteryCharging ? Theme.success : Theme.textPrimary
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: I18n.tr("controlCenter.battery")
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                        }

                        Text {
                            text: SystemStatus.batteryCharging ? I18n.tr("controlCenter.charging") : I18n.tr("controlCenter.onBattery")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                        }
                    }

                    Text {
                        text: SystemStatus.battery ? String(SystemStatus.batteryPercent) + "%" : "--"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }
                }
            }

            // Atualizações (resumo; clique abre Configurações > Atualizações)
            Rectangle {
                width: parent.width
                height: updatesRow.implicitHeight + 20
                radius: Theme.radiusMd
                color: updatesMouse.containsMouse
                    ? Theme.withAlpha(Theme.bgHigh, 0.62)
                    : Theme.withAlpha(Theme.bgHigh, 0.45)
                border.width: 1
                border.color: Theme.withAlpha(Theme.outline, 0.5)

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.effectiveDurFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curveStandard
                    }
                }

                RowLayout {
                    id: updatesRow
                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 10

                    BitIcon {
                        name: "sync"
                        size: 18
                        color: cc.updateSummaryColor
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            width: parent.width
                            text: I18n.tr("controlCenter.updates")
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactStrongSize
                            font.weight: Theme.compactStrongWeight
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Text {
                            width: parent.width
                            text: cc.updateSummary
                            color: cc.updateSummaryColor
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            wrapMode: Text.WordWrap
                        }

                        Rectangle {
                            visible: Updates.applying
                            width: parent.width
                            height: 3
                            radius: 1.5
                            color: Theme.withAlpha(Theme.textSecondary, 0.22)
                            clip: true

                            Rectangle {
                                height: parent.height
                                radius: parent.radius
                                width: Updates.progressIndeterminate
                                    ? parent.width * 0.32
                                    : parent.width * Math.max(0, Math.min(1, Updates.progress / 100))
                                color: Theme.accent
                            }
                        }
                    }

                    BitIcon {
                        name: "chevron-down"
                        size: 16
                        color: Theme.textSecondary
                        rotation: -90
                    }
                }

                MouseArea {
                    id: updatesMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        cc.close();
                        cc.updatesRequested();
                    }
                }
            }
        }
        }
    }

    component ToggleTile: Rectangle {
        id: tile

        property string icon: ""
        property string iconVariant: "regular"
        property string label: ""
        property string subtitle: ""
        property bool active: false
        property bool tileEnabled: true

        signal clicked()

        radius: Theme.radiusMd
        color: !tileEnabled
            ? Theme.withAlpha(Theme.bgHigh, 0.25)
            : (active ? Theme.accentContainer : Theme.withAlpha(Theme.bgHigh, 0.45))
        border.width: 1
        border.color: active ? Theme.tabActiveBorder : Theme.withAlpha(Theme.outline, 0.5)
        opacity: tileEnabled ? 1.0 : 0.62
        scale: tileMouse.pressed ? 0.985 : 1.0

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                Layout.alignment: Qt.AlignVCenter
                radius: 8
                color: tile.active
                    ? Theme.withAlpha(Theme.accentContainerText, 0.12)
                    : Theme.withAlpha(Theme.textSecondary, 0.10)

                BitIcon {
                    anchors.centerIn: parent
                    name: tile.icon
                    variant: tile.iconVariant
                    size: 17
                    color: tile.active ? Theme.accentContainerText : Theme.textPrimary
                }
            }

            Column {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    width: parent.width
                    text: tile.label
                    color: tile.active ? Theme.accentContainerText : Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.compactStrongSize
                    font.weight: Theme.compactStrongWeight
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    width: parent.width
                    text: tile.subtitle
                    color: tile.active
                        ? Theme.withAlpha(Theme.accentContainerText, 0.78)
                        : Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.captionSize
                    font.weight: Theme.captionWeight
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: tile.tileEnabled
            cursorShape: tile.tileEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: tile.clicked()
        }
    }
}
