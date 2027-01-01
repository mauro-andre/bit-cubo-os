import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// OSD (on-screen display) do Bit Cubo Shell: pill de vidro para volume,
// microfone, brilho da tela, luz do teclado e Manter acordado. Posição, duração
// e tipos visíveis vêm de Config (osd.*). Passivo (não captura teclado/foco).
PanelWindow {
    id: osd

    property bool shown: false
    property string kind: "volume" // volume | mic | brightness | kbd-brightness
    property int value: 0
    property bool muted: false
    property bool keepAwakeEnabled: false
    property int keepAwakeMinutes: 0
    property string colorHex: "#000000"

    readonly property bool isMic: osd.kind === "mic"
    readonly property bool isKeepAwake: osd.kind === "keep-awake"
    readonly property bool isColor: osd.kind === "color"
    readonly property string keepAwakeText: {
        if (!osd.keepAwakeEnabled)
            return I18n.tr("osd.keepAwakeOff");
        if (osd.keepAwakeMinutes <= 0)
            return I18n.tr("osd.keepAwakeOn");
        var m = osd.keepAwakeMinutes;
        var label = (m >= 60 && (m % 60) === 0) ? (m / 60) + " h" : m + " min";
        return I18n.tr("osd.keepAwakeTimed", label);
    }
    readonly property string osdIcon: {
        if (osd.kind === "keep-awake")
            return "eye";
        if (osd.kind === "volume") {
            if (osd.muted)
                return "speaker-mute";
            if (osd.value < 34)
                return "speaker-0";
            if (osd.value < 67)
                return "speaker-1";
            return "speaker";
        }
        if (osd.kind === "brightness")
            return "sun";
        if (osd.kind === "kbd-brightness")
            return "keyboard";
        if (osd.kind === "mic")
            return osd.muted ? "mic-mute" : "mic";
        return "info";
    }
    readonly property color osdColor: {
        if (osd.kind === "keep-awake")
            return osd.keepAwakeEnabled ? Theme.accent : Theme.textSecondary;
        return osd.muted && (osd.kind === "volume" || osd.kind === "mic")
            ? Theme.gold
            : Theme.accent;
    }
    readonly property string micText: osd.muted
        ? I18n.tr("osd.micMuted")
        : I18n.tr("osd.micActive")

    WlrLayershell.namespace: "bitcubo-shell-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: Config.osdPosition === "top-center"
        bottom: Config.osdPosition !== "top-center"
        left: Config.osdPosition === "bottom-left"
        right: Config.osdPosition === "bottom-right"
    }
    margins {
        top: Theme.barHeight + 12
        bottom: 92
        left: 16
        right: 16
    }
    implicitWidth: 320
    implicitHeight: 50
    color: "transparent"
    visible: osd.shown || pill.opacity > 0.001
    focusable: false
    exclusionMode: ExclusionMode.Ignore

    // Blur real apenas atrás da pílula (ext-background-effect-v1).
    BackgroundEffect.blurRegion: Region {
        item: pill
        radius: 25
    }

    function kindEnabled(kind) {
        if (kind === "volume")
            return Config.osdShowVolume;
        if (kind === "mic")
            return Config.osdShowMic;
        if (kind === "brightness")
            return Config.osdShowBrightness;
        if (kind === "kbd-brightness")
            return Config.osdShowKeyboard;
        if (kind === "keep-awake")
            return Config.osdShowKeepAwake;
        if (kind === "color")
            return Config.osdShowColor;
        return true;
    }

    function show(newKind, newValue, newMuted) {
        var k = String(newKind);
        if (!osd.kindEnabled(k))
            return;
        osd.kind = k;
        osd.value = Math.max(0, Math.min(100, Math.round(Number(newValue) || 0)));
        osd.muted = newMuted === true;
        osd.shown = true;
        hideTimer.restart();
    }

    function showVolume(percent, muted) {
        show("volume", percent, muted === true);
    }

    function showBrightness(percent) {
        show("brightness", percent, false);
    }

    function showKbdBrightness(percent) {
        show("kbd-brightness", percent, false);
    }

    function showMic(muted) {
        show("mic", muted ? 0 : 100, muted === true);
    }

    function showColor(hex) {
        if (!osd.kindEnabled("color"))
            return;
        var h = String(hex || "").trim().toUpperCase();
        if (!/^#[0-9A-F]{6}$/.test(h))
            return;
        osd.colorHex = h;
        osd.show("color", 100, false);
    }

    function showKeepAwake(enabled, minutes) {
        if (!osd.kindEnabled("keep-awake"))
            return;
        osd.keepAwakeEnabled = enabled === true;
        var m = Number(minutes);
        osd.keepAwakeMinutes = (isFinite(m) && m > 0) ? Math.round(m) : 0;
        osd.show("keep-awake", osd.keepAwakeEnabled ? 100 : 0, false);
    }

    function hide() {
        osd.shown = false;
    }

    Timer {
        id: hideTimer
        interval: Config.osdDurationMs
        repeat: false
        onTriggered: osd.shown = false
    }

    GlassSurface {
        id: pill
        anchors.fill: parent
        glassRadius: height / 2
        tint: Theme.glassPopup
        opacity: osd.shown ? 1 : 0
        scale: osd.shown ? 1 : 0.96
        y: osd.shown ? 0 : 4

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }
        Behavior on y {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            BitIcon {
                visible: !osd.isColor
                name: osd.osdIcon
                size: 20
                color: osd.osdColor

                Behavior on color {
                    ColorAnimation { duration: Theme.effectiveDurFast }
                }
            }

            Rectangle {
                visible: osd.isColor
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                Layout.alignment: Qt.AlignVCenter
                radius: 6
                color: osd.colorHex
                border.width: 1
                border.color: Theme.glassBorder
            }

            Text {
                visible: osd.isMic || osd.isKeepAwake || osd.isColor
                Layout.fillWidth: true
                text: osd.isColor
                    ? I18n.tr("osd.colorCopied", osd.colorHex)
                    : (osd.isKeepAwake ? osd.keepAwakeText : osd.micText)
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactStrongSize
                font.weight: Theme.compactStrongWeight
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Rectangle {
                visible: !osd.isMic && !osd.isKeepAwake && !osd.isColor
                Layout.fillWidth: true
                height: 6
                radius: 3
                color: Theme.withAlpha(Theme.textSecondary, 0.22)
                clip: true

                Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: parent.width * Math.max(0, Math.min(1, osd.value / 100))
                    color: osd.osdColor

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.effectiveDurFast
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.curveStandard
                        }
                    }
                    Behavior on color {
                        ColorAnimation { duration: Theme.effectiveDurFast }
                    }
                }
            }

            Text {
                visible: !osd.isMic && !osd.isKeepAwake && !osd.isColor
                Layout.preferredWidth: 40
                horizontalAlignment: Text.AlignRight
                text: String(osd.value) + "%"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactStrongSize
                font.weight: Theme.compactStrongWeight
            }
        }
    }
}
