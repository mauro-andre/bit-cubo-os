import QtQuick
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// Fundo do Bit Cubo Shell: wallpaper da marca na camada background do layer-shell.
PanelWindow {
    id: bg

    WlrLayershell.namespace: "bitcubo-shell-bg"
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: Theme.bgBase
    focusable: false
    exclusionMode: ExclusionMode.Ignore

    Image {
        anchors.fill: parent
        source: Theme.dark
            ? "file:///usr/share/bit-cubo/wallpapers/dark/bit-cubo-dark-wave-center.png"
            : "file:///usr/share/bit-cubo/wallpapers/light/bit-cubo-light-wave-center.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.withAlpha(Theme.bgBase, 0.12)
    }
}
