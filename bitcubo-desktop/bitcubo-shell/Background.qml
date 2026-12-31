import QtQuick
import Quickshell
import Quickshell.Wayland

// Fundo do PoC: wallpaper Bit Cubo na camada background do layer-shell.
PanelWindow {
    id: bg
    property var theme: null

    WlrLayershell.namespace: "bitcubo-shell-bg"
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: theme ? theme.bgBase : "#060c11"
    focusable: false
    exclusionMode: ExclusionMode.Ignore

    Image {
        anchors.fill: parent
        source: bg.theme && bg.theme.dark
            ? "file:///usr/share/bit-cubo/wallpapers/dark/bit-cubo-dark-wave-center.png"
            : "file:///usr/share/bit-cubo/wallpapers/light/bit-cubo-light-wave-center.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: bg.theme ? bg.theme.withAlpha(bg.theme.bgBase, 0.12) : "transparent"
    }
}
