import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Modules.Plugins

// bitcuboTerminal — daemon: mantém ~/.config/kitty/bit-cubo-theme.conf
// sincronizado com o modo claro/escuro do DMS e recarrega o kitty (SIGUSR1).
PluginComponent {
    id: root

    property bool pending: false

    function applyTheme() {
        if (themeProc.running) {
            root.pending = true;
            return;
        }
        var light = typeof SessionData !== "undefined" && SessionData.isLightMode === true;
        var src = light
            ? "/usr/share/bit-cubo/kitty/bit-cubo-light.conf"
            : "/usr/share/bit-cubo/kitty/bit-cubo-dark.conf";
        var cmd = "mkdir -p \"$HOME/.config/kitty\""
            + " && install -m 0644 '" + src + "' \"$HOME/.config/kitty/bit-cubo-theme.conf\""
            + " && (pkill -USR1 -x kitty >/dev/null 2>&1 || true)";
        themeProc.command = ["sh", "-c", cmd];
        themeProc.running = true;
    }

    Process {
        id: themeProc
        onExited: exitCode => {
            if (root.pending) {
                root.pending = false;
                root.applyTheme();
            }
        }
    }

    Connections {
        target: SessionData
        function onIsLightModeChanged() {
            root.applyTheme();
        }
        function onLoaded() {
            root.applyTheme();
        }
    }

    Component.onCompleted: applyTheme()
}
