import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// OSD (on-screen display) do Bit Cubo Shell: pill de vidro no centro inferior
// para volume, microfone, brilho da tela e brilho do teclado retroiluminado.
// Passivo (não captura teclado/foco), some sozinho após ~1,9 s.
PanelWindow {
    id: osd

    property bool shown: false
    property string kind: "volume" // volume | mic | brightness | kbd-brightness
    property int value: 0
    property bool muted: false

    readonly property bool isMic: osd.kind === "mic"
    readonly property string osdIcon: {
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
    readonly property color osdColor: osd.muted && (osd.kind === "volume" || osd.kind === "mic")
        ? Theme.gold
        : Theme.accent
    readonly property string micText: osd.muted
        ? I18n.tr("osd.micMuted")
        : I18n.tr("osd.micActive")

    WlrLayershell.namespace: "bitcubo-shell-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors { bottom: true }
    margins { bottom: 92 }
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

    function show(newKind, newValue, newMuted) {
        osd.kind = String(newKind);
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

    function hide() {
        osd.shown = false;
    }

    Timer {
        id: hideTimer
        interval: 1900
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
                name: osd.osdIcon
                size: 20
                color: osd.osdColor

                Behavior on color {
                    ColorAnimation { duration: Theme.effectiveDurFast }
                }
            }

            Text {
                visible: osd.isMic
                Layout.fillWidth: true
                text: osd.micText
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactStrongSize
                font.weight: Theme.compactStrongWeight
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Rectangle {
                visible: !osd.isMic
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
                visible: !osd.isMic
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
