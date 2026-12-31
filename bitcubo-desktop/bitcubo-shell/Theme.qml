import QtQuick

// Tokens iniciais do PoC (espelham bitcubo-ui/tokens/bitcubo.tokens.json).
// A partir da Fase 0.5 serão gerados do JSON; por ora ficam explícitos.
QtObject {
    id: t
    property bool dark: true

    // Cores por papel
    readonly property color bgBase: dark ? "#060c11" : "#ffffff"
    readonly property color bgLow: dark ? "#0d1620" : "#f5f8fa"
    readonly property color bgSurface: dark ? "#14212e" : "#eef3f7"
    readonly property color bgHigh: dark ? "#1a2b3d" : "#e4ebf1"
    readonly property color bgHighest: dark ? "#24384c" : "#d8e3ec"
    readonly property color textPrimary: dark ? "#d7e3ec" : "#1b3a57"
    readonly property color textSecondary: dark ? "#8fa6b8" : "#5b7285"
    readonly property color accent: dark ? "#1ecdbc" : "#23bdbc"
    readonly property color accentOn: "#060c11"
    readonly property color accentContainer: dark ? "#12413d" : "#b9f1ec"
    readonly property color accentContainerText: dark ? "#d7f7f3" : "#0d4b47"
    readonly property color gold: dark ? "#e0a82e" : "#8a6d1f"
    readonly property color error: dark ? "#d64545" : "#b91c1c"
    readonly property color success: dark ? "#21db97" : "#178055"
    readonly property color outline: dark ? "#263646" : "#ccd6e0"
    readonly property color separator: dark ? "#1b2937" : "#dfe7ee"

    // Vidro / superfícies flutuantes
    readonly property color glassBg: dark
        ? Qt.rgba(0.078, 0.129, 0.180, 0.86)
        : Qt.rgba(1.0, 1.0, 1.0, 0.86)
    readonly property color glassBorder: dark
        ? Qt.rgba(0.84, 0.89, 0.93, 0.14)
        : Qt.rgba(0.11, 0.23, 0.34, 0.12)
    readonly property color hoverBg: dark
        ? Qt.rgba(0.84, 0.89, 0.93, 0.08)
        : Qt.rgba(0.11, 0.23, 0.34, 0.07)
    readonly property color pressBg: dark
        ? Qt.rgba(0.84, 0.89, 0.93, 0.14)
        : Qt.rgba(0.11, 0.23, 0.34, 0.12)
    readonly property color tabActiveBg: dark
        ? Qt.rgba(0.071, 0.255, 0.239, 0.90)
        : Qt.rgba(0.725, 0.945, 0.925, 0.90)

    // Tipografia
    readonly property string fontFamily: "Noto Sans"
    readonly property string monoFamily: "JetBrains Mono"
    readonly property int fontSizeCaption: 11
    readonly property int fontSizeCompact: 13
    readonly property int fontSizeBody: 14
    readonly property int fontSizeSubtitle: 16

    // Geometria
    readonly property int barHeight: 40
    readonly property int tabHeight: 30
    readonly property int iconPx: 18
    readonly property int radiusXs: 6
    readonly property int radiusSm: 8
    readonly property int radiusMd: 10
    readonly property int radiusLg: 12
    readonly property int radiusXl: 14
    readonly property int spacingXs: 4
    readonly property int spacingSm: 8
    readonly property int spacingMd: 12
    readonly property int spacingLg: 16

    // Movimento
    readonly property int durFast: 100
    readonly property int durBase: 160
    readonly property int durMedium: 220
    readonly property int durSlow: 300
    readonly property var curveStandard: [0.2, 0.0, 0.0, 1.0]
    readonly property var curveDecelerate: [0.0, 0.0, 0.0, 1.0]
    readonly property var curveAccelerate: [0.3, 0.0, 1.0, 1.0]
    readonly property int wideColumnPercent: 65

    function withAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
}
