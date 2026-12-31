import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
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

    // Estado compartilhado (SystemStatus): áudio, Bluetooth, rede, bateria.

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
                    icon: SystemStatus.wifiEnabled ? "wifi" : "wifi-off"
                    label: I18n.tr("controlCenter.wifi")
                    subtitle: !SystemStatus.wifiAvailable
                        ? I18n.tr("controlCenter.noWifi")
                        : (SystemStatus.wifiEnabled
                            ? (SystemStatus.netSummary.wifiName.length > 0 ? SystemStatus.netSummary.wifiName : I18n.tr("controlCenter.on"))
                            : I18n.tr("controlCenter.off"))
                    active: SystemStatus.wifiEnabled
                    tileEnabled: SystemStatus.wifiAvailable
                    onClicked: SystemStatus.toggleWifi()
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
                    onClicked: SystemStatus.toggleBluetooth()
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
                            ? (SystemStatus.netSummary.type === "wifi" ? "wifi" : "cable")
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
