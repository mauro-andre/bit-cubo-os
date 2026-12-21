import QtQuick
import Quickshell
import qs.Common
import qs.Services

// bitcuboPwa — launcher: PWAs na busca global do DMS (sem prefixo).
// Enter: pwa-open.sh foca a janela existente no niri ou lança o app pelo .desktop.
QtObject {
    id: root

    property var pluginService: null
    property string pluginId: "bitcuboPwa"
    property string trigger: ""

    signal itemsChanged()

    function registry() {
        if (!pluginService)
            return [];
        var items = pluginService.getGlobalVar("bitcuboPwa", "registry", []);
        return Array.isArray(items) ? items : [];
    }

    function getItems(query) {
        var text = String(query || "").trim().toLowerCase();
        var reg = registry();
        var results = [];
        for (var i = 0; i < reg.length; i++) {
            var app = reg[i];
            if (!app || !app.name)
                continue;
            var name = String(app.name);
            var haystack = (name + " pwa " + String(app.desktop_id || "")).toLowerCase();
            if (text !== "" && haystack.indexOf(text) === -1)
                continue;
            results.push({
                id: app.id || app.desktop_id,
                name: name,
                comment: "PWA · " + String(app.url || "app web"),
                icon: app.icon && app.icon.length > 0 ? "image:" + app.icon : "material:apps",
                action: app.desktop_id || app.id,
                categories: ["PWA"],
                keywords: ["pwa", "web app", String(app.desktop_id || "")]
            });
        }
        return results;
    }

    function executeItem(item) {
        if (!item || !item.action)
            return;
        Quickshell.execDetached(["/usr/libexec/bit-cubo/pwa-open.sh", String(item.action)]);
    }
}
