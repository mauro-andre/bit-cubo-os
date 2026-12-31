import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Bluetooth
import Quickshell.Networking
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

    signal settingsRequested()

    WlrLayershell.namespace: "bitcubo-shell-control-center"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: cc.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: cc.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    // ── Backends ────────────────────────────────────────────────────────

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var audio: (cc.audioSink && cc.audioSink.audio) ? cc.audioSink.audio : null
    readonly property bool hasAudio: cc.audio !== null
    readonly property bool audioMuted: cc.audio ? cc.audio.muted === true : false
    readonly property int volumePercent: cc.audio
        ? Math.round(Math.max(0, Math.min(1, Number(cc.audio.volume) || 0)) * 100)
        : 0

    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btAvailable: cc.btAdapter !== null
    readonly property bool btEnabled: cc.btAvailable && cc.btAdapter.enabled === true

    readonly property var netDevices: (Networking && Networking.devices) ? (Networking.devices.values || []) : []
    readonly property var wifiDevice: {
        var list = cc.netDevices || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].type === DeviceType.Wifi)
                return list[i];
        }
        return null;
    }
    readonly property bool wifiAvailable: cc.wifiDevice !== null
    readonly property bool wifiEnabled: cc.wifiAvailable && Networking.wifiEnabled === true

    readonly property var netSummary: {
        var list = cc.netDevices || [];
        var result = { "connected": false, "name": "", "type": "", "wifiName": "" };
        for (var i = 0; i < list.length; i++) {
            var d = list[i];
            if (!d || d.connected !== true)
                continue;
            var isWifi = d.type === DeviceType.Wifi;
            var iface = String(d.name || "");
            if (iface.toLowerCase() === "lo")
                continue;
            var name = "";
            if (isWifi && d.networks) {
                var nets = d.networks.values || [];
                for (var j = 0; j < nets.length; j++) {
                    if (nets[j] && nets[j].connected === true) {
                        name = String(nets[j].name || "");
                        result.wifiName = name;
                        break;
                    }
                }
            } else if (!isWifi && d.network && d.network.name) {
                name = String(d.network.name);
            }
            if (name.length === 0)
                name = iface;
            if (name.length === 0)
                continue;
            if (!result.connected || (!isWifi && result.type === "wifi")) {
                result.connected = true;
                result.name = name;
                result.type = isWifi ? "wifi" : "wired";
            }
        }
        return result;
    }

    readonly property var battery: UPower.displayDevice
    readonly property bool batteryVisible: cc.battery !== null && cc.battery.isLaptopBattery === true
    readonly property bool batteryCharging: cc.battery !== null
        && (cc.battery.state === UPowerDeviceState.Charging || cc.battery.state === UPowerDeviceState.FullyCharged)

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

    function open() {
        hideTimer.stop();
        cc.opened = true;
        cc.contentShown = false;
        cc.slide = 16;
        cc.refreshBrightness();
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
        height: bodyColumn.implicitHeight + 20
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

        Column {
            id: bodyColumn
            x: 10
            y: 10
            width: parent.width - 20
            spacing: 10
            z: 1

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
                    icon: cc.wifiEnabled ? "wifi" : "wifi-off"
                    label: I18n.tr("controlCenter.wifi")
                    subtitle: !cc.wifiAvailable
                        ? I18n.tr("controlCenter.noWifi")
                        : (cc.wifiEnabled
                            ? (cc.netSummary.wifiName.length > 0 ? cc.netSummary.wifiName : I18n.tr("controlCenter.on"))
                            : I18n.tr("controlCenter.off"))
                    active: cc.wifiEnabled
                    tileEnabled: cc.wifiAvailable
                    onClicked: Networking.wifiEnabled = !cc.wifiEnabled
                }

                ToggleTile {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64
                    icon: cc.btEnabled ? "bluetooth" : "bluetooth-off"
                    label: I18n.tr("controlCenter.bluetooth")
                    subtitle: !cc.btAvailable
                        ? I18n.tr("controlCenter.noBluetooth")
                        : (cc.btEnabled ? I18n.tr("controlCenter.on") : I18n.tr("controlCenter.off"))
                    active: cc.btEnabled
                    tileEnabled: cc.btAvailable
                    onClicked: cc.btAdapter.enabled = !cc.btEnabled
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
                            icon: cc.audioMuted ? "speaker-mute" : "speaker"
                            iconSize: 16
                            buttonSize: 26
                            enabled: cc.hasAudio
                            iconColor: cc.hasAudio ? Theme.textPrimary : Theme.textSecondary
                            accessibleName: cc.audioMuted ? I18n.tr("controlCenter.unmute") : I18n.tr("controlCenter.mute")
                            onClicked: {
                                if (cc.audio)
                                    cc.audio.muted = !cc.audioMuted;
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: cc.hasAudio
                                    ? (String(cc.audioSink.description || cc.audioSink.nickname || cc.audioSink.name || "").length > 0
                                        ? String(cc.audioSink.description || cc.audioSink.nickname || cc.audioSink.name)
                                        : I18n.tr("controlCenter.audio"))
                                    : I18n.tr("controlCenter.noAudio")
                                color: cc.hasAudio ? Theme.textPrimary : Theme.textSecondary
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
                            text: cc.hasAudio ? String(cc.volumePercent) + "%" : "--"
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
                        enabled: cc.hasAudio
                        value: cc.hasAudio ? Number(cc.audio.volume || 0) : 0
                        onMoved: function(v) {
                            if (cc.audio)
                                cc.audio.volume = v;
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
                        name: cc.netSummary.type === "wifi" ? "wifi" : "globe"
                        size: 18
                        color: cc.netSummary.connected ? Theme.accent : Theme.textSecondary
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            width: parent.width
                            text: cc.netSummary.connected ? cc.netSummary.name : I18n.tr("controlCenter.disconnected")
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
                                if (cc.netSummary.type === "wifi")
                                    detail = I18n.tr("controlCenter.wifiNetwork");
                                else if (cc.netSummary.type === "wired")
                                    detail = I18n.tr("controlCenter.wiredNetwork");
                                return detail + " · " + (cc.netSummary.connected ? I18n.tr("controlCenter.connected") : I18n.tr("controlCenter.disconnected"));
                            }
                            color: cc.netSummary.connected ? Theme.textSecondary : Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }

                    Rectangle {
                        visible: cc.netSummary.connected
                        width: 8
                        height: 8
                        radius: 4
                        color: Theme.accent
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

            // Bateria (somente em laptop com bateria)
            Rectangle {
                visible: cc.batteryVisible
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
                        name: cc.batteryCharging ? "battery-charge" : "battery"
                        size: 18
                        color: cc.batteryCharging ? Theme.success : Theme.textPrimary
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
                            text: cc.batteryCharging ? I18n.tr("controlCenter.charging") : I18n.tr("controlCenter.onBattery")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                        }
                    }

                    Text {
                        text: cc.battery ? String(Math.round(Number(cc.battery.percentage) || 0)) + "%" : "--"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                    }
                }
            }
        }
    }

    component ToggleTile: Rectangle {
        id: tile

        property string icon: ""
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
