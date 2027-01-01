import QtQuick
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// Fundo do Bit Cubo Shell: wallpaper configurado (dark/light) na camada
// background do layer-shell, aplicado ao vivo quando Config muda.
PanelWindow {
    id: bg

    readonly property string currentWallpaper: Theme.dark ? Config.wallpaperDark : Config.wallpaperLight

    function wallpaperUrl(path) {
        var p = String(path || "").trim();
        if (p.length === 0)
            return "";
        if (p.indexOf("file://") === 0)
            return p;
        if (p.charAt(0) !== "/")
            p = "/" + p;
        var parts = p.split("/");
        for (var i = 0; i < parts.length; i++)
            parts[i] = encodeURIComponent(parts[i]);
        return "file://" + parts.join("/");
    }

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
        source: bg.wallpaperUrl(bg.currentWallpaper)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        cache: false
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.withAlpha(Theme.bgBase, 0.12)
    }
}
