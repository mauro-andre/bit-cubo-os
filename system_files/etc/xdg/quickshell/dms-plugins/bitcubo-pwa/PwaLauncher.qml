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

    readonly property string webCli: Quickshell.env("BITCUBO_WEB_CLI") || "bitcubo-web"

    function tr(term) {
        var args = Array.prototype.slice.call(arguments, 1);
        var candidates = (typeof I18n.localeCandidates === "function") ? I18n.localeCandidates() : [];
        var isPt = false;
        if (candidates.length > 0) {
            for (var i = 0; i < candidates.length; i++) {
                if (String(candidates[i]).toLowerCase().indexOf("pt") === 0) {
                    isPt = true;
                    break;
                }
            }
        } else {
            var locale = String((typeof SessionData !== "undefined" && SessionData.locale) || Qt.locale().name || "").toLowerCase();
            isPt = locale.indexOf("pt") === 0;
        }
        var value = isPt ? I18n.trFor("bitcuboPwa", term) : term;
        for (var j = 0; j < args.length; j++)
            value = value.arg(args[j]);
        return value;
    }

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
                comment: tr("Web app · %1", app.url || ""),
                icon: app.icon && app.icon.length > 0 ? "image:" + app.icon : "material:apps",
                action: app.desktop_id || app.id,
                categories: ["PWA"],
                keywords: ["pwa", "web app", String(app.desktop_id || "")],
                source: app.source || "",
                slug: app.slug || "",
                desktop_id: app.desktop_id || "",
                wm_class: app.wm_class || "",
                url: app.url || ""
            });
        }
        return results;
    }

    function getContextMenuActions(item) {
        if (!item || item.source !== "bitcubo-web" || !item.desktop_id)
            return [];
        var actions = [];
        var pinned = (typeof SessionData !== "undefined" && Array.isArray(SessionData.barPinnedApps))
            ? SessionData.barPinnedApps.indexOf(item.desktop_id) !== -1
            : false;
        actions.push({
            icon: pinned ? "keep_off" : "push_pin",
            text: tr(pinned ? "Unpin from Bit Cubo Tasks" : "Pin to Bit Cubo Tasks"),
            action: function() {
                if (typeof SessionData === "undefined")
                    return;
                var pins = (SessionData.barPinnedApps || []).slice();
                if (pinned) {
                    pins = pins.filter(function(p) { return p !== item.desktop_id; });
                } else if (pins.indexOf(item.desktop_id) === -1) {
                    pins.push(item.desktop_id);
                }
                SessionData.setBarPinnedApps(pins);
            }
        });
        actions.push({
            icon: "delete",
            text: tr("Uninstall"),
            action: function() {
                if (typeof SessionData !== "undefined" && Array.isArray(SessionData.barPinnedApps)) {
                    var next = SessionData.barPinnedApps.filter(function(p) { return p !== item.desktop_id; });
                    if (next.length !== SessionData.barPinnedApps.length)
                        SessionData.setBarPinnedApps(next);
                }
                Quickshell.execDetached([webCli, "uninstall", String(item.slug || item.id)]);
            }
        });
        return actions;
    }

    function executeItem(item) {
        if (!item || !item.action)
            return;
        Quickshell.execDetached(["/usr/libexec/bit-cubo/pwa-open.sh", String(item.action)]);
    }
}
