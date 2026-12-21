import QtQuick
import Quickshell.Io
import qs.Common
import qs.Modules.Plugins

// bitcuboPwa — daemon: registry vivo de PWAs instalados pelo Chromium.
// Escaneia ~/.local/share/applications/chrome-*.desktop a cada 5s e publica
// no estado global do PluginService pro launcher (surface "launcher").
PluginComponent {
    id: root

    property var registry: []

    function refresh() {
        if (scanProcess.running)
            return;
        scanProcess.running = true;
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Process {
        id: scanProcess
        command: ["/usr/libexec/bit-cubo/pwa-list.sh"]

        stdout: StdioCollector {
            onStreamFinished: {
                var items = [];
                var raw = String(text || "").trim();
                if (raw.length > 0) {
                    try {
                        var parsed = JSON.parse(raw);
                        if (Array.isArray(parsed))
                            items = parsed;
                    } catch (e) {
                        console.warn("bitcuboPwa: JSON invalido do pwa-list:", e);
                    }
                }
                root.registry = items;
                if (root.pluginService) {
                    root.pluginService.setGlobalVar("bitcuboPwa", "registry", items);
                    root.pluginService.requestLauncherUpdate("bitcuboPwa");
                }
            }
        }
    }
}
