// GERADO por scripts/generate.py a partir de tokens/bitcubo.tokens.json.
// NÃO EDITE À MÃO: altere os tokens e rode o gerador.

pragma Singleton

import QtQuick

QtObject {
    id: theme

    // Tema ativo. O shell/app define no início (env, config ou IPC).
    property bool dark: true
    property bool reduceMotion: false
    // Escala de depuração/ajuste de motion (1 = tokens normais).
    property real motionScale: 1

    // ── Cores por papel ────────────────────────────────────────────────
    readonly property color bgBase: dark ? "#060c11" : "#ffffff"
    readonly property color bgLow: dark ? "#0d1620" : "#f5f8fa"
    readonly property color bgSurface: dark ? "#14212e" : "#eef3f7"
    readonly property color bgHigh: dark ? "#1a2b3d" : "#e4ebf1"
    readonly property color bgHighest: dark ? "#24384c" : "#d8e3ec"
    readonly property color textPrimary: dark ? "#d7e3ec" : "#1b3a57"
    readonly property color textSecondary: dark ? "#8fa6b8" : "#5b7285"
    readonly property color textDisabled: dark ? Qt.rgba(0.843137, 0.890196, 0.92549, 0.38) : Qt.rgba(0.105882, 0.227451, 0.341176, 0.38)
    readonly property color accent: dark ? "#1ecdbc" : "#23bdbc"
    readonly property color accentOn: dark ? "#060c11" : "#060c11"
    readonly property color accentContainer: dark ? "#12413d" : "#b9f1ec"
    readonly property color accentContainerText: dark ? "#d7f7f3" : "#0d4b47"
    readonly property color gold: dark ? "#e0a82e" : "#8a6d1f"
    readonly property color goldContainer: dark ? "#463612" : "#f3e3b8"
    readonly property color goldContainerText: dark ? "#f7e9c0" : "#3d3010"
    readonly property color error: dark ? "#d64545" : "#b91c1c"
    readonly property color warning: dark ? "#e0a82e" : "#8a6d1f"
    readonly property color success: dark ? "#21db97" : "#178055"
    readonly property color info: dark ? "#1ecdbc" : "#168f86"
    readonly property color outline: dark ? "#263646" : "#ccd6e0"
    readonly property color separator: dark ? "#1b2937" : "#dfe7ee"
    readonly property color focusRing: dark ? "#1ecdbc" : "#23bdbc"
    readonly property color scrim: dark ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0.0235294, 0.0470588, 0.0666667, 0.35)
    readonly property color hoverBg: dark ? Qt.rgba(0.843137, 0.890196, 0.92549, 0.07) : Qt.rgba(0.105882, 0.227451, 0.341176, 0.06)
    readonly property color pressBg: dark ? Qt.rgba(0.843137, 0.890196, 0.92549, 0.13) : Qt.rgba(0.105882, 0.227451, 0.341176, 0.11)
    readonly property color tabActiveBg: dark ? Qt.rgba(0.0705882, 0.254902, 0.239216, 0.88) : Qt.rgba(0.72549, 0.945098, 0.92549, 0.88)
    readonly property color tabActiveBorder: dark ? Qt.rgba(0.117647, 0.803922, 0.737255, 0.35) : Qt.rgba(0.137255, 0.741176, 0.737255, 0.4)
    readonly property color barTint: dark ? Qt.rgba(0.0235294, 0.0470588, 0.0666667, 0.56) : Qt.rgba(1, 1, 1, 0.58)
    readonly property color barFallback: dark ? Qt.rgba(0.0235294, 0.0470588, 0.0666667, 0.94) : Qt.rgba(0.960784, 0.972549, 0.980392, 0.94)
    readonly property color glassPopup: dark ? Qt.rgba(0.0784314, 0.129412, 0.180392, 0.8) : Qt.rgba(1, 1, 1, 0.84)
    readonly property color glassBorder: dark ? Qt.rgba(0.843137, 0.890196, 0.92549, 0.12) : Qt.rgba(0.105882, 0.227451, 0.341176, 0.1)
    readonly property color glassOutline: dark ? Qt.rgba(0.843137, 0.890196, 0.92549, 0.06) : Qt.rgba(0.105882, 0.227451, 0.341176, 0.05)
    readonly property color glassHighlight: dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.65)
    readonly property color onError: dark ? "#ffffff" : "#ffffff"

    // ── Vidro ──────────────────────────────────────────────────────────
    readonly property real blurPx: 56
    readonly property real noise: 0.02
    readonly property real glassBorderWidth: 1

    // ── Motion ─────────────────────────────────────────────────────────
    readonly property int durInstant: 0
    readonly property int durFast: 100
    readonly property int durBase: 160
    readonly property int durMedium: 220
    readonly property int durSlow: 300
    readonly property int durEmphasized: 420
    readonly property int effectiveDurInstant: reduceMotion ? 0 : Math.round(durInstant * motionScale)
    readonly property int effectiveDurFast: reduceMotion ? 0 : Math.round(durFast * motionScale)
    readonly property int effectiveDurBase: reduceMotion ? 0 : Math.round(durBase * motionScale)
    readonly property int effectiveDurMedium: reduceMotion ? 0 : Math.round(durMedium * motionScale)
    readonly property int effectiveDurSlow: reduceMotion ? 0 : Math.round(durSlow * motionScale)
    readonly property int effectiveDurEmphasized: reduceMotion ? 0 : Math.round(durEmphasized * motionScale)
    readonly property var curveStandard: [0.2, 0, 0, 1]
    readonly property var curveDecelerate: [0, 0, 0, 1]
    readonly property var curveAccelerate: [0.3, 0, 1, 1]
    readonly property var curveEmphasized: [0.2, 0, 0, 1]

    // ── Geometria ──────────────────────────────────────────────────────
    readonly property int radiusXs: 6
    readonly property int radiusSm: 8
    readonly property int radiusMd: 10
    readonly property int radiusLg: 12
    readonly property int radiusXl: 14
    readonly property int radiusFull: 999
    readonly property int spaceXxs: 2
    readonly property int spaceXs: 4
    readonly property int spaceSm: 8
    readonly property int spaceMd: 12
    readonly property int spaceLg: 16
    readonly property int spaceXl: 20
    readonly property int spaceXxl: 24
    readonly property int spaceXxxl: 32
    readonly property int spaceHuge: 40
    readonly property int spaceXhuge: 48

    // ── Tipografia ─────────────────────────────────────────────────────
    readonly property string fontFamily: "Inter"
    readonly property string fontFamilyFallback: "Noto Sans"
    readonly property string monoFamily: "JetBrains Mono"
    readonly property int weightRegular: 400
    readonly property int weightMedium: 500
    readonly property int weightSemibold: 600
    readonly property int weightBold: 700
    readonly property int displaySize: 28
    readonly property int displayLineHeight: 34
    readonly property int displayWeight: 600
    readonly property int titleSize: 20
    readonly property int titleLineHeight: 26
    readonly property int titleWeight: 600
    readonly property int subtitleSize: 16
    readonly property int subtitleLineHeight: 22
    readonly property int subtitleWeight: 500
    readonly property int bodySize: 14
    readonly property int bodyLineHeight: 20
    readonly property int bodyWeight: 400
    readonly property int bodyStrongSize: 14
    readonly property int bodyStrongLineHeight: 20
    readonly property int bodyStrongWeight: 500
    readonly property int compactSize: 13
    readonly property int compactLineHeight: 18
    readonly property int compactWeight: 400
    readonly property int compactStrongSize: 13
    readonly property int compactStrongLineHeight: 18
    readonly property int compactStrongWeight: 500
    readonly property int captionSize: 11
    readonly property int captionLineHeight: 14
    readonly property int captionWeight: 500
    readonly property int captionStrongSize: 11
    readonly property int captionStrongLineHeight: 14
    readonly property int captionStrongWeight: 600
    readonly property int monoSize: 13
    readonly property int monoLineHeight: 20
    readonly property int monoWeight: 400

    // ── Layout ─────────────────────────────────────────────────────────
    readonly property int barHeight: 40
    readonly property int barContentHeight: 30
    readonly property int rowHeight: 44
    readonly property int rowHeightTall: 56
    readonly property int buttonHeight: 36
    readonly property int iconButtonSize: 32
    readonly property int iconPx: 20
    readonly property int tabHeight: 30
    readonly property int tabIconPx: 16
    readonly property int tabRadius: 9
    readonly property int tabMinWidth: 136
    readonly property int tabMaxWidth: 224
    readonly property int tabTitleMaxWidth: 136
    readonly property int tabActionPx: 20
    readonly property int tabActionGap: 2
    readonly property int wideColumnPercent: 65
    readonly property int defaultColumnPercent: 50

    // ── Helpers ────────────────────────────────────────────────────────
    function withAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, a)));
    }
    function mix(a, b, t) {
        var k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }
    function toggleDark() { dark = !dark; }
    function setDark(value) { dark = !!value; }
}
