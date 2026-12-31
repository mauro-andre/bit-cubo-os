import QtQuick
import QtQuick.Effects
import "icons/IconCatalog.js" as Catalog

// Ícone semântico do Bit Cubo UI.
// - Catálogo curado em icons/icons.json (Fluent Regular/Filled, MIT; depois Bit Cubo Icons).
// - Colorização em runtime via MultiEffect (SVG normalizado em branco).
// - Nome desconhecido cai para arquivo direto em icons/ (ex.: "custom.svg").
Item {
    id: root

    property string name: ""
    property int size: Theme.iconPx
    property color color: Theme.textPrimary
    property string variant: "regular" // "regular" | "filled"

    implicitWidth: size
    implicitHeight: size

    Image {
        id: img
        anchors.fill: parent
        source: Catalog.resolve(root.name, root.variant, Qt.resolvedUrl("icons/"))
        sourceSize.width: Math.max(1, Math.round(root.size * 2))
        sourceSize.height: Math.max(1, Math.round(root.size * 2))
        fillMode: Image.PreserveAspectFit
        asynchronous: false
        smooth: true
        visible: status === Image.Ready
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.color
            brightness: 0.0
            saturation: 0.0
            autoPaddingEnabled: false
        }
    }
}
