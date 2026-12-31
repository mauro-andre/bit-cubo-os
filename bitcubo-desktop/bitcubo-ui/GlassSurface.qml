import QtQuick

// Superfície de vidro Lucid: tinta + borda + brilho superior.
// O blur atrás da superfície vem do compositor (niri background-effect no
// namespace da camada); sem blur o tint ainda mantém contraste/legibilidade.
Rectangle {
    id: root

    property bool fallback: false // true = sem blur disponível (tinta mais opaca)
    property real glassRadius: Theme.radiusXl
    property color tint: fallback ? Theme.barFallback : Theme.glassPopup

    radius: glassRadius
    color: tint
    border.width: Theme.glassBorderWidth
    border.color: Theme.glassBorder
    antialiasing: true

    // Brilho sutil no topo (luminoso sem glow decorativo).
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, root.radius - 1)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.glassHighlight }
            GradientStop { position: 0.45; color: "transparent" }
            GradientStop { position: 1.0; color: "transparent" }
        }
        antialiasing: true
    }
}
