import QtQuick
import QtQuick.Effects

// Ícone do PoC: catálogo curado em bitcubo-ui/icons (Fluent Regular, MIT).
Item {
    id: root
    property string name: ""
    property int size: 20
    property color color: "#ffffff"

    implicitWidth: size
    implicitHeight: size

    Image {
        id: img
        anchors.fill: parent
        source: Qt.resolvedUrl("icons/" + root.name + ".svg")
        sourceSize.width: Math.max(1, Math.round(root.size * 2))
        sourceSize.height: Math.max(1, Math.round(root.size * 2))
        fillMode: Image.PreserveAspectFit
        asynchronous: false
        smooth: true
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
