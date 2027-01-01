import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../bitcubo-ui"

// Painel de configurações do Bit Cubo Shell (MVP): Aparência, Barra e abas,
// Notificações, Atalhos e Sobre. Overlay centrado em vidro, sem scrim (scrim
// fica reservado para o launcher); fecha com Esc ou clique fora.
PanelWindow {
    id: settings

    property bool opened: false
    property bool contentShown: false
    property string currentPage: "appearance"
    property var niri: null

    // Wi-Fi/Bluetooth nas configurações (escaneiam só enquanto a página está aberta)
    property var wifiPromptTarget: null
    property string wifiPassword: ""

    WlrLayershell.namespace: "bitcubo-shell-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: settings.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: settings.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    // Blur real do compositor (ext-background-effect-v1) apenas atrás do cartão.
    BackgroundEffect.blurRegion: Region {
        item: panel
        radius: Theme.radiusXl
    }

    readonly property string shellCli: Quickshell.env("BITCUBO_SHELL_CLI") || "bitcubo-shell"

    readonly property var pageGroups: [
        {
            "id": "personalization",
            "label": I18n.tr("settings.groupPersonalization"),
            "pages": [
                { "id": "appearance", "icon": "sun", "label": I18n.tr("settings.appearance") },
                { "id": "wallpaper", "icon": "image", "label": I18n.tr("settings.wallpaper") },
                { "id": "display", "icon": "display", "label": I18n.tr("settings.display") },
                { "id": "bar", "icon": "column", "label": I18n.tr("settings.bar") },
                { "id": "keyboard", "icon": "keyboard", "label": I18n.tr("settings.keyboard") },
                { "id": "osd", "icon": "eye", "label": I18n.tr("settings.osd") }
            ]
        },
        {
            "id": "behavior",
            "label": I18n.tr("settings.groupBehavior"),
            "pages": [
                { "id": "launcher", "icon": "apps", "label": I18n.tr("settings.launcher") },
                { "id": "notifications", "icon": "bell", "label": I18n.tr("settings.notifications") },
                { "id": "shortcuts", "icon": "keyboard", "label": I18n.tr("settings.shortcuts") }
            ]
        },
        {
            "id": "connectivity",
            "label": I18n.tr("settings.groupConnectivity"),
            "pages": [
                { "id": "wifi", "icon": "wifi", "label": I18n.tr("settings.wifi") },
                { "id": "bluetooth", "icon": "bluetooth", "label": I18n.tr("settings.bluetooth") }
            ]
        },
        {
            "id": "system",
            "label": I18n.tr("settings.groupSystem"),
            "pages": [
                { "id": "updates", "icon": "sync", "label": I18n.tr("settings.updates") },
                { "id": "session", "icon": "lock", "label": I18n.tr("settings.session") },
                { "id": "terminal", "icon": "terminal", "label": I18n.tr("settings.terminal") },
                { "id": "about", "icon": "info", "label": I18n.tr("settings.about") }
            ]
        }
    ]

    readonly property var pages: {
        var out = [];
        for (var g = 0; g < settings.pageGroups.length; g++) {
            var list = settings.pageGroups[g].pages || [];
            for (var i = 0; i < list.length; i++)
                out.push(list[i]);
        }
        return out;
    }

    component SectionTitle: Text {
        color: Theme.textSecondary
        font.family: Theme.fontFamily
        font.pixelSize: Theme.captionSize
        font.weight: Theme.captionStrongWeight
        font.letterSpacing: 0.6
        font.capitalization: Font.AllUppercase
    }

    component WallpaperCard: Rectangle {
        id: card

        property string mode: "dark"
        property string path: ""
        property string title: ""

        readonly property bool selected: card.mode === "light"
            ? Config.wallpaperLight === card.path
            : Config.wallpaperDark === card.path

        width: 166
        height: 124
        radius: Theme.radiusLg
        color: card.selected
            ? Theme.accentContainer
            : (cardMouse.containsMouse ? Theme.withAlpha(Theme.bgHigh, 0.55) : Theme.withAlpha(Theme.bgHigh, 0.35))
        border.width: 1
        border.color: card.selected
            ? Theme.tabActiveBorder
            : Theme.withAlpha(Theme.outline, 0.55)
        scale: cardMouse.pressed ? 0.985 : 1.0

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }

        Column {
            x: 8
            y: 8
            width: parent.width - 16
            spacing: 6

            Rectangle {
                width: parent.width
                height: 80
                radius: Theme.radiusMd
                color: Theme.bgHigh
                clip: true

                Image {
                    anchors.fill: parent
                    source: settings.wallpaperUrl(card.path)
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 320
                    sourceSize.height: 180
                    asynchronous: true
                    smooth: true
                }

                Rectangle {
                    visible: card.selected
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    width: 22
                    height: 22
                    radius: 11
                    color: Theme.accent

                    BitIcon {
                        anchors.centerIn: parent
                        name: "check"
                        size: 14
                        color: Theme.accentOn
                    }
                }
            }

            Text {
                width: parent.width
                text: card.title
                color: card.selected ? Theme.accentContainerText : Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactStrongSize
                font.weight: card.selected ? Theme.compactStrongWeight : Theme.compactWeight
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: settings.selectWallpaper(card.mode, card.path)
        }
    }

    readonly property string pwaListCli: Quickshell.env("BITCUBO_PWA_LIST_CLI") || "/usr/libexec/bit-cubo/pwa-list.sh"
    readonly property string pwaOpenCli: Quickshell.env("BITCUBO_PWA_OPEN_CLI") || "/usr/libexec/bit-cubo/pwa-open.sh"
    readonly property string webCli: Quickshell.env("BITCUBO_WEB_CLI") || "bitcubo-web"
    property var webApps: []
    property var wallpapers: []

    readonly property var shortcutGroups: [
        {
            "label": I18n.tr("settings.sectionShortcutsShell"),
            "items": [
                { "label": I18n.tr("shortcuts.launcher"), "keys": "Mod+Space" },
                { "label": I18n.tr("shortcuts.clipboard"), "keys": "Mod+V" },
                { "label": I18n.tr("shortcuts.controlCenter"), "keys": "Mod+A" },
                { "label": I18n.tr("shortcuts.notifications"), "keys": "Mod+Ctrl+N" },
                { "label": I18n.tr("shortcuts.settings"), "keys": "Mod+Comma" },
                { "label": I18n.tr("shortcuts.powerMenu"), "keys": "Mod+X" }
            ]
        },
        {
            "label": I18n.tr("settings.sectionShortcutsSystem"),
            "items": [
                { "label": I18n.tr("shortcuts.lock"), "keys": "Mod+Alt+L" },
                { "label": I18n.tr("shortcuts.keepAwake"), "keys": "Mod+Alt+I" },
                { "label": I18n.tr("shortcuts.colorPicker"), "keys": "Mod+Shift+C" },
                { "label": I18n.tr("shortcuts.overview"), "keys": "Mod+O" },
                { "label": I18n.tr("shortcuts.terminal"), "keys": "Mod+T" },
                { "label": I18n.tr("shortcuts.quit"), "keys": "Mod+Shift+E" }
            ]
        },
        {
            "label": I18n.tr("settings.sectionShortcutsMedia"),
            "items": [
                { "label": I18n.tr("shortcuts.volume"), "keys": "XF86AudioRaise/LowerVolume" },
                { "label": I18n.tr("shortcuts.mute"), "keys": "XF86AudioMute" },
                { "label": I18n.tr("shortcuts.brightness"), "keys": "XF86MonBrightnessUp/Down" },
                { "label": I18n.tr("shortcuts.kbdBrightness"), "keys": "XF86KbdBrightnessUp/Down" },
                { "label": I18n.tr("shortcuts.kbdToggle"), "keys": "XF86KbdLightOnOff" }
            ]
        }
    ]

    readonly property var keyboardLayoutNames: {
        var kl = settings.niri ? settings.niri.keyboardLayouts : null;
        return (kl && kl.names && typeof kl.names.length === "number") ? kl.names : [];
    }
    readonly property int keyboardLayoutIndex: {
        var kl = settings.niri ? settings.niri.keyboardLayouts : null;
        var i = kl ? Number(kl.current_idx) : 0;
        return isFinite(i) ? Math.max(0, Math.round(i)) : 0;
    }

    readonly property var keyboardLayoutOptions: [
        {
            "value": "br,us",
            "label": I18n.tr("settings.kbdBrUs"),
            "desc": I18n.tr("settings.kbdBrUsDesc")
        },
        {
            "value": "us,br",
            "label": I18n.tr("settings.kbdUsBr"),
            "desc": I18n.tr("settings.kbdUsBrDesc")
        },
        {
            "value": "br",
            "label": I18n.tr("settings.kbdBrOnly"),
            "desc": I18n.tr("settings.kbdBrOnlyDesc")
        },
        {
            "value": "us",
            "label": I18n.tr("settings.kbdUsOnly"),
            "desc": I18n.tr("settings.kbdUsOnlyDesc")
        }
    ]

    function keyboardLayoutCode(name) {
        var n = String(name || "").toLowerCase();
        if (n.indexOf("portug") >= 0 || n === "br" || n.indexOf("brazil") >= 0)
            return "br";
        if (n.indexOf("english") >= 0 || n === "us" || n.indexOf("united states") >= 0)
            return "us";
        return "";
    }

    function keyboardLayoutCodes() {
        var names = settings.keyboardLayoutNames || [];
        var codes = [];
        for (var i = 0; i < names.length; i++) {
            var c = settings.keyboardLayoutCode(names[i]);
            if (c.length > 0)
                codes.push(c);
        }
        return codes.join(",");
    }

    function refreshKeyboardLayouts() {
        if (settings.niri && typeof settings.niri.refreshKeyboardLayouts === "function")
            settings.niri.refreshKeyboardLayouts();
    }

    function setKeyboardLayouts(codes) {
        var value = String(codes || "").trim();
        if (value.length === 0)
            return;
        Quickshell.execDetached([settings.shellCli, "keyboard", "set", value]);
        keyboardReloadTimer.restart();
    }

    function syncNetworkScanning() {
        var wifiOn = settings.opened && settings.currentPage === "wifi"
            && SystemStatus.wifiAvailable && SystemStatus.wifiEnabled;
        var btOn = settings.opened && settings.currentPage === "bluetooth"
            && SystemStatus.btAvailable && SystemStatus.btEnabled;
        SystemStatus.scanWifi(wifiOn);
        SystemStatus.scanBluetooth(btOn);
    }

    function connectNetwork(network) {
        if (!network || network.stateChanging === true || network.connected === true)
            return;
        if (SystemStatus.wifiNeedsPassword(network)) {
            settings.wifiPromptTarget = network;
            settings.wifiPassword = "";
            return;
        }
        SystemStatus.connectWifi(network, "");
    }

    function cancelWifiPrompt() {
        settings.wifiPromptTarget = null;
        settings.wifiPassword = "";
    }

    function submitWifiPassword() {
        var target = settings.wifiPromptTarget;
        var psk = settings.wifiPassword;
        settings.wifiPromptTarget = null;
        settings.wifiPassword = "";
        if (target && psk.length > 0)
            SystemStatus.connectWifi(target, psk);
    }

    onOpenedChanged: {
        if (!settings.opened) {
            SystemStatus.scanWifi(false);
            SystemStatus.scanBluetooth(false);
        }
    }

    function loadWebApps() {
        if (!webAppsProc.running)
            webAppsProc.running = true;
    }

    function loadWallpapers() {
        if (!wallpapersProc.running)
            wallpapersProc.running = true;
    }

    function wallpaperDisplayName(path) {
        var p = String(path || "");
        var base = p.substring(p.lastIndexOf("/") + 1);
        base = base.replace(/\.[^.]+$/, "");
        base = base.replace(/^bit-cubo-/, "");
        base = base.replace(/[-_]+/g, " ").trim();
        if (base.length === 0)
            return p;
        return base.charAt(0).toUpperCase() + base.slice(1);
    }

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

    function parseWallpapers(text) {
        var lines = String(text || "").split("\n");
        var list = [];
        var seen = ({});
        for (var i = 0; i < lines.length; i++) {
            var line = String(lines[i] || "");
            if (line.length === 0)
                continue;
            var tab = line.indexOf("\t");
            if (tab <= 0)
                continue;
            var mode = line.substring(0, tab);
            var path = line.substring(tab + 1);
            if ((mode !== "dark" && mode !== "light") || path.length === 0)
                continue;
            var key = mode + "\t" + path;
            if (seen[key])
                continue;
            seen[key] = true;
            list.push({ "mode": mode, "path": path, "name": settings.wallpaperDisplayName(path) });
        }
        settings.wallpapers = list;
    }

    function wallpapersForMode(mode) {
        var m = mode === "light" ? "light" : "dark";
        var out = [];
        var seen = ({});
        var list = settings.wallpapers || [];
        for (var i = 0; i < list.length; i++) {
            var item = list[i];
            if (!item || item.mode !== m)
                continue;
            out.push(item);
            seen[item.path] = true;
        }
        var current = m === "light" ? Config.wallpaperLight : Config.wallpaperDark;
        if (current.length > 0 && !seen[current])
            out.push({ "mode": m, "path": current, "name": settings.wallpaperDisplayName(current) });
        return out;
    }

    function selectWallpaper(mode, path) {
        if (mode === "light")
            Config.setWallpaperLight(String(path || ""));
        else
            Config.setWallpaperDark(String(path || ""));
    }

    function osdPositionLabel(pos) {
        if (pos === "top-center")
            return I18n.tr("settings.osdPosTopCenter");
        if (pos === "bottom-right")
            return I18n.tr("settings.osdPosBottomRight");
        if (pos === "bottom-left")
            return I18n.tr("settings.osdPosBottomLeft");
        return I18n.tr("settings.osdPosBottomCenter");
    }

    function osdKindEnabled(kind) {
        if (kind === "volume")
            return Config.osdShowVolume;
        if (kind === "mic")
            return Config.osdShowMic;
        if (kind === "brightness")
            return Config.osdShowBrightness;
        if (kind === "keyboard")
            return Config.osdShowKeyboard;
        if (kind === "keepAwake")
            return Config.osdShowKeepAwake;
        if (kind === "color")
            return Config.osdShowColor;
        return true;
    }

    function stripDesktopId(id) {
        return String(id || "").replace(/\.desktop$/, "");
    }

    function webPinId(app) {
        if (!app)
            return "";
        return settings.stripDesktopId(
            app.desktop_id || app.id || app.slug || app.wm_class || app.name || "");
    }

    function isWebPinned(app) {
        var pid = settings.webPinId(app);
        return pid.length > 0 && (Config.pinIds || []).indexOf(pid) !== -1;
    }

    function toggleWebPin(app) {
        var pid = settings.webPinId(app);
        if (pid.length === 0)
            return;
        var pins = (Config.pinIds || []).slice();
        var idx = pins.indexOf(pid);
        if (idx === -1)
            pins.push(pid);
        else
            pins.splice(idx, 1);
        Config.setPins(pins);
    }

    function webIconSource(app) {
        var ic = String(app && app.icon ? app.icon : "");
        if (ic.indexOf("/") === 0)
            return "file://" + ic;
        if (ic.indexOf("file://") === 0 || ic.indexOf("image:") === 0)
            return ic;
        return "";
    }

    function openWebApp(app) {
        if (!app)
            return;
        if (app.source === "bitcubo-web" && app.slug)
            Quickshell.execDetached([settings.webCli, "app", String(app.slug)]);
        else
            Quickshell.execDetached([settings.pwaOpenCli, String(app.desktop_id || app.id)]);
    }

    function selectKeyboardLayout(index) {
        Quickshell.execDetached(["niri", "msg", "action", "switch-layout", String(index)]);
    }

    function pageTitle() {
        for (var i = 0; i < settings.pages.length; i++) {
            if (settings.pages[i].id === settings.currentPage)
                return settings.pages[i].label;
        }
        return "";
    }

    function appEntry(appId) {
        try {
            if (typeof DesktopEntries !== "undefined" && DesktopEntries.heuristicLookup)
                return DesktopEntries.heuristicLookup(String(appId || ""));
        } catch (e) {}
        return null;
    }

    function appName(appId) {
        var e = settings.appEntry(appId);
        if (e && e.name && String(e.name).length > 0)
            return String(e.name);
        return String(appId || "?");
    }

    function appIconSource(appId) {
        var e = settings.appEntry(appId);
        var icon = e && e.icon && String(e.icon).length > 0 ? String(e.icon) : String(appId || "");
        try {
            return Quickshell.iconPath(icon, true);
        } catch (err) {
            return "";
        }
    }

    function removePin(appId) {
        var pins = (Config.pinIds || []).filter(function(p) { return p !== appId; });
        Config.setPins(pins);
    }

    // ── Display (niri outputs) ──────────────────────────────────────────
    readonly property var displayOutputs: settings.niri ? (settings.niri.outputs || ({})) : ({})
    readonly property var displayOutputList: {
        var map = settings.displayOutputs || ({});
        var names = Object.keys(map);
        names.sort();
        var list = [];
        for (var i = 0; i < names.length; i++) {
            var name = names[i];
            var o = map[name];
            if (!o)
                continue;
            var modes = settings.modesOf(o);
            var cm = settings.currentDisplayMode(o);
            var logical = o.logical || ({});
            var scale = Number(logical.scale || 1);
            list.push({
                "name": name,
                "make": String(o.make || ""),
                "model": String(o.model || ""),
                "modes": modes,
                "currentMode": cm,
                "resKey": cm ? (String(cm.width) + "x" + String(cm.height)) : "",
                "resLabel": cm ? (String(cm.width) + " × " + String(cm.height)) : "—",
                "modeValue": cm ? (String(cm.width) + "x" + String(cm.height) + "@" + (Number(cm.refresh_rate) / 1000).toFixed(3)) : "",
                "refreshRate": cm ? Number(cm.refresh_rate) : 0,
                "scale": scale,
                "scalePct": Math.round(scale * 100),
                "transform": settings.normalizeTransform(logical.transform),
                "x": Number(logical.x || 0),
                "y": Number(logical.y || 0),
                "width": Number(logical.width || 0),
                "height": Number(logical.height || 0),
                "vrrSupported": o.vrr_supported === true,
                "vrrEnabled": o.vrr_enabled === true
            });
        }
        return list;
    }
    property string pendingScaleOutput: ""
    property string pendingScaleValue: ""
    property int pendingScalePct: 100
    property bool pendingScaleApplying: false

    function modesOf(out) {
        if (!out)
            return [];
        var m = out.modes;
        return (m && typeof m.length === "number") ? m : [];
    }

    function currentDisplayMode(out) {
        if (!out)
            return null;
        var modes = settings.modesOf(out);
        var cm = out.current_mode;
        if (cm && typeof cm === "object" && cm.width)
            return cm;
        var idx = Number(cm);
        if (isFinite(idx) && idx >= 0 && idx < modes.length)
            return modes[idx];
        return modes.length > 0 ? modes[0] : null;
    }

    function normalizeTransform(raw) {
        var k = String(raw || "normal").toLowerCase().replace(/[^a-z0-9]/g, "");
        if (k === "rotate90" || k === "90" || k === "90deg")
            return "90";
        if (k === "rotate180" || k === "180" || k === "180deg")
            return "180";
        if (k === "rotate270" || k === "270" || k === "270deg")
            return "270";
        if (k === "flipped" || k === "flipped0")
            return "flipped";
        if (k === "flipped90" || k === "rotate90flipped")
            return "flipped-90";
        if (k === "flipped180" || k === "rotate180flipped")
            return "flipped-180";
        if (k === "flipped270" || k === "rotate270flipped")
            return "flipped-270";
        return "normal";
    }

    function outputSubtitle(out) {
        if (!out)
            return "";
        var s = (String(out.make || "").trim() + " " + String(out.model || "").trim()).trim();
        return s.length > 0 ? s : I18n.tr("settings.displayMonitor");
    }

    function resolutionOptions(out) {
        var modes = settings.modesOf(out);
        var seen = ({});
        var list = [];
        for (var i = 0; i < modes.length; i++) {
            var m = modes[i];
            var key = String(m.width) + "x" + String(m.height);
            if (seen[key])
                continue;
            seen[key] = true;
            list.push({
                "label": String(m.width) + " × " + String(m.height),
                "value": key,
                "pixels": Number(m.width) * Number(m.height),
                "width": Number(m.width),
                "height": Number(m.height)
            });
        }
        list.sort(function(a, b) {
            if (b.pixels !== a.pixels)
                return b.pixels - a.pixels;
            if (b.width !== a.width)
                return b.width - a.width;
            return b.height - a.height;
        });
        return list;
    }

    function formatRefresh(mHz) {
        var hz = Number(mHz) / 1000;
        if (!isFinite(hz))
            return "—";
        if (Math.abs(hz - Math.round(hz)) < 0.005)
            return String(Math.round(hz)) + " Hz";
        return hz.toFixed(2) + " Hz";
    }

    function refreshOptions(out) {
        if (!out || !out.resKey)
            return [];
        var parts = String(out.resKey).split("x");
        var w = Number(parts[0]);
        var h = Number(parts[1]);
        var modes = settings.modesOf(out);
        var seen = ({});
        var list = [];
        for (var i = 0; i < modes.length; i++) {
            var m = modes[i];
            if (Number(m.width) !== w || Number(m.height) !== h)
                continue;
            var rr = Number(m.refresh_rate);
            if (seen[rr])
                continue;
            seen[rr] = true;
            list.push({
                "label": settings.formatRefresh(rr),
                "value": String(w) + "x" + String(h) + "@" + (rr / 1000).toFixed(3),
                "refresh": rr
            });
        }
        list.sort(function(a, b) { return b.refresh - a.refresh; });
        return list;
    }

    function runDisplaySet(output, key, value) {
        Quickshell.execDetached([
            settings.shellCli, "display", "set", String(output), String(key), String(value)
        ]);
    }

    function applyDisplayArrangement(spec) {
        var text = String(spec || "").trim();
        if (text.length === 0)
            return;
        Quickshell.execDetached([settings.shellCli, "display", "layout", text]);
    }

    function applyDisplayPreset(kind) {
        var list = settings.displayOutputList || [];
        if (list.length === 0)
            return;
        var parts = [];
        var i;
        if (kind === "auto") {
            for (i = 0; i < list.length; i++)
                parts.push(String(list[i].name) + "=auto");
        } else if (kind === "horizontal") {
            var maxH = 0;
            for (i = 0; i < list.length; i++)
                maxH = Math.max(maxH, Number(list[i].height || 0));
            var x = 0;
            for (i = 0; i < list.length; i++) {
                var h = Number(list[i].height || 0);
                var y = Math.round((maxH - h) / 2);
                parts.push(String(list[i].name) + "=" + String(x) + "," + String(y));
                x += Number(list[i].width || 0);
            }
        } else if (kind === "vertical") {
            var maxW = 0;
            for (i = 0; i < list.length; i++)
                maxW = Math.max(maxW, Number(list[i].width || 0));
            var y2 = 0;
            for (i = 0; i < list.length; i++) {
                var w = Number(list[i].width || 0);
                var x2 = Math.round((maxW - w) / 2);
                parts.push(String(list[i].name) + "=" + String(x2) + "," + String(y2));
                y2 += Number(list[i].height || 0);
            }
        }
        if (parts.length > 0)
            settings.applyDisplayArrangement(parts.join(";"));
    }

    function selectResolution(out, resKey) {
        if (!out)
            return;
        var opts = settings.refreshOptions({ "resKey": String(resKey), "modes": out.modes });
        if (opts.length === 0)
            return;
        var pick = opts[0];
        for (var i = 0; i < opts.length; i++) {
            if (Number(opts[i].refresh) === Number(out.refreshRate)) {
                pick = opts[i];
                break;
            }
        }
        settings.runDisplaySet(out.name, "mode", pick.value);
    }

    function requestDisplayScale(output, pct) {
        settings.pendingScaleOutput = String(output);
        settings.pendingScalePct = Math.round(Number(pct));
        settings.pendingScaleValue = String(settings.pendingScalePct / 100);
        settings.pendingScaleApplying = false;
        displayScaleTimer.restart();
    }

    function onDisplayOutputsChanged() {
        if (!settings.pendingScaleApplying)
            return;
        settings.pendingScaleApplying = false;
        settings.pendingScaleOutput = "";
        settings.pendingScaleValue = "";
        displayScaleSafety.stop();
    }

    Connections {
        target: settings.niri
        function onOutputsChanged() {
            settings.onDisplayOutputsChanged();
        }
    }

    Timer {
        id: displayScaleTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (settings.pendingScaleOutput.length === 0)
                return;
            settings.runDisplaySet(settings.pendingScaleOutput, "scale", settings.pendingScaleValue);
            settings.pendingScaleApplying = true;
            displayScaleSafety.restart();
        }
    }

    Timer {
        id: displayScaleSafety
        interval: 1800
        repeat: false
        onTriggered: {
            settings.pendingScaleApplying = false;
            settings.pendingScaleOutput = "";
            settings.pendingScaleValue = "";
        }
    }

    Process {
        id: webAppsProc
        command: [settings.pwaListCli]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse(String(text || "[]"));
                    settings.webApps = Array.isArray(arr) ? arr : [];
                } catch (e) {
                    settings.webApps = [];
                }
            }
        }
    }

    Process {
        id: wallpapersProc
        command: [
            "sh", "-c",
            "for mode in dark light; do for dir in /usr/share/bit-cubo/wallpapers/$mode \"$HOME/.local/share/bit-cubo/wallpapers/$mode\"; do [ -d \"$dir\" ] || continue; for f in \"$dir\"/*.png \"$dir\"/*.jpg \"$dir\"/*.jpeg \"$dir\"/*.webp; do [ -f \"$f\" ] || continue; printf '%s\\t%s\\n' \"$mode\" \"$f\"; done; done; done | sort -u"
        ]
        stdout: StdioCollector {
            onStreamFinished: settings.parseWallpapers(text)
        }
    }

    Timer {
        id: hideTimer
        interval: Math.max(60, Theme.effectiveDurFast)
        repeat: false
        onTriggered: {
            if (!settings.contentShown)
                settings.opened = false;
        }
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (settings.opened)
                focusCatcher.forceActiveFocus();
        }
    }

    Timer {
        id: keyboardReloadTimer
        interval: 550
        repeat: false
        onTriggered: settings.refreshKeyboardLayouts()
    }

    function open(page) {
        hideTimer.stop();
        settings.opened = true;
        settings.contentShown = false;
        if (page && page.length > 0)
            settings.currentPage = page;
        if (settings.currentPage === "updates")
            Updates.refreshStatus();
        if (settings.currentPage === "launcher")
            settings.loadWebApps();
        if (settings.currentPage === "wallpaper")
            settings.loadWallpapers();
        if (settings.currentPage === "keyboard")
            settings.refreshKeyboardLayouts();
        settings.syncNetworkScanning();
        Qt.callLater(function() {
            if (settings.opened) {
                settings.contentShown = true;
                focusTimer.restart();
            }
        });
    }

    function close() {
        if (!settings.opened)
            return;
        settings.wifiPromptTarget = null;
        settings.wifiPassword = "";
        SystemStatus.scanWifi(false);
        SystemStatus.scanBluetooth(false);
        settings.contentShown = false;
        hideTimer.restart();
    }

    function toggle() {
        if (settings.opened && settings.contentShown)
            settings.close();
        else
            settings.open();
    }

    onCurrentPageChanged: {
        if (!settings.opened)
            return;
        if (settings.currentPage === "updates")
            Updates.refreshStatus();
        else if (settings.currentPage === "launcher")
            settings.loadWebApps();
        else if (settings.currentPage === "wallpaper")
            settings.loadWallpapers();
        else if (settings.currentPage === "keyboard")
            settings.refreshKeyboardLayouts();
        settings.syncNetworkScanning();
    }

    Item {
        id: focusCatcher
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: settings.close()
    }

    MouseArea {
        anchors.fill: parent
        onClicked: settings.close()
    }

    Item {
        id: panel
        anchors.centerIn: parent
        width: Math.min(800, settings.width - 60)
        height: Math.min(650, settings.height - 80)
        opacity: settings.contentShown ? 1 : 0
        scale: settings.contentShown ? 1 : 0.97

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        GlassSurface {
            anchors.fill: parent
            glassRadius: Theme.radiusXl
            tint: Theme.glassPopup
        }

        // Sidebar
        Item {
            x: 12
            y: 14
            width: 206
            height: parent.height - 28
            z: 1

            Text {
                id: sidebarTitle
                x: 6
                text: I18n.tr("settings.title")
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.subtitleSize
                font.weight: Theme.weightSemibold
            }

            Flickable {
                id: sidebarFlick
                anchors.top: sidebarTitle.bottom
                anchors.topMargin: 14
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: sidebarFooter.top
                anchors.bottomMargin: 8
                contentWidth: width
                contentHeight: sidebarNav.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                KineticScroll { flickable: sidebarFlick }

                Column {
                    id: sidebarNav
                    width: sidebarFlick.width
                    spacing: 8

                Repeater {
                    model: settings.pageGroups

                    delegate: Column {
                        id: navGroup
                        property var group: modelData
                        width: parent.width
                        spacing: 2

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.bottomMargin: 2
                            text: navGroup.group.label
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionStrongWeight
                            font.letterSpacing: 0.6
                            font.capitalization: Font.AllUppercase
                        }

                        Repeater {
                            model: navGroup.group.pages

                            delegate: Rectangle {
                                width: navGroup.width
                                height: 32
                                radius: Theme.radiusMd
                                color: settings.currentPage === modelData.id
                                    ? Theme.accentContainer
                                    : (navMouse.containsMouse ? Theme.hoverBg : "transparent")
                                border.width: settings.currentPage === modelData.id ? 1 : 0
                                border.color: Theme.tabActiveBorder

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.effectiveDurFast
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.curveStandard
                                    }
                                }

                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 10
                                    spacing: 10

                                    BitIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: modelData.icon
                                        size: 18
                                        color: settings.currentPage === modelData.id
                                            ? Theme.accentContainerText
                                            : Theme.textSecondary
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        color: settings.currentPage === modelData.id
                                            ? Theme.accentContainerText
                                            : Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactStrongSize
                                        font.weight: settings.currentPage === modelData.id
                                            ? Theme.compactStrongWeight
                                            : Theme.compactWeight
                                    }
                                }

                                MouseArea {
                                    id: navMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: settings.currentPage = modelData.id
                                }
                            }
                        }
                    }
                }
                }
            }

            Text {
                id: sidebarFooter
                anchors.left: parent.left
                anchors.leftMargin: 6
                anchors.bottom: parent.bottom
                text: "Bit Cubo Shell 0.1"
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.captionSize
                font.weight: Theme.captionWeight
            }
        }

        Rectangle {
            x: 222
            y: 14
            width: 1
            height: parent.height - 28
            color: Theme.separator
        }

        // Conteúdo
        Item {
            x: 238
            y: 14
            width: parent.width - 238 - 16
            height: parent.height - 28
            z: 1

            RowLayout {
                id: contentHeader
                width: parent.width
                height: 34
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: settings.pageTitle()
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.titleSize
                    font.weight: Theme.titleWeight
                    elide: Text.ElideRight
                }

                IconButton {
                    icon: "close"
                    iconSize: 15
                    buttonSize: 28
                    accessibleName: I18n.tr("bar.close")
                    onClicked: settings.close()
                }
            }

            Flickable {
                id: pageFlick
                anchors.top: contentHeader.bottom
                anchors.topMargin: 10
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                clip: true
                contentWidth: width
                contentHeight: pageColumn.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                KineticScroll { flickable: pageFlick }

                Column {
                    id: pageColumn
                    width: pageFlick.width
                    spacing: 16

                    // ── Aparência ──────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "appearance"
                        width: parent.width
                        spacing: 14

                        SectionTitle {
                            text: I18n.tr("settings.sectionThemeLanguage")
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: I18n.tr("settings.theme")
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.bodyStrongWeight
                                }

                                Text {
                                    text: I18n.tr("settings.themeDesc")
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }

                            Row {
                                spacing: 6

                                BitChip {
                                    icon: "moon"
                                    label: I18n.tr("settings.dark")
                                    selected: Config.theme === "dark"
                                    chipHeight: 28
                                    onClicked: Config.setTheme("dark")
                                }

                                BitChip {
                                    icon: "sun"
                                    label: I18n.tr("settings.light")
                                    selected: Config.theme === "light"
                                    chipHeight: 28
                                    onClicked: Config.setTheme("light")
                                }
                            }
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: I18n.tr("settings.language")
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.bodyStrongWeight
                                }

                                Text {
                                    text: I18n.tr("settings.languageDesc")
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }

                            Row {
                                spacing: 6

                                BitChip {
                                    label: I18n.tr("settings.languageAuto")
                                    selected: Config.language === "auto"
                                    chipHeight: 28
                                    onClicked: Config.setLanguage("auto")
                                }

                                BitChip {
                                    label: I18n.tr("settings.langEn")
                                    selected: Config.language === "en_US"
                                    chipHeight: 28
                                    onClicked: Config.setLanguage("en_US")
                                }

                                BitChip {
                                    label: I18n.tr("settings.langPt")
                                    selected: Config.language === "pt_BR"
                                    chipHeight: 28
                                    onClicked: Config.setLanguage("pt_BR")
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.separator
                            opacity: 0.7
                        }

                        SectionTitle {
                            text: I18n.tr("settings.sectionMotionGlass")
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: I18n.tr("settings.reduceMotion")
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.bodyStrongWeight
                                }

                                Text {
                                    text: I18n.tr("settings.reduceMotionDesc")
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }

                            BitSwitch {
                                checked: Config.reduceMotion
                                onToggled: function(value) {
                                    Config.setReduceMotion(value);
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: 8

                            RowLayout {
                                width: parent.width
                                spacing: 8

                                Column {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        text: I18n.tr("settings.blurIntensity")
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.bodyStrongSize
                                        font.weight: Theme.bodyStrongWeight
                                    }

                                    Text {
                                        text: I18n.tr("settings.blurIntensityDesc")
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionWeight
                                        wrapMode: Text.WordWrap
                                        width: parent.width
                                    }
                                }

                                Text {
                                    text: String(Config.blurStrength) + " px"
                                    color: Theme.accent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.weightSemibold
                                }
                            }

                            BitSlider {
                                width: parent.width
                                from: Config.blurStrengthMin
                                to: Config.blurStrengthMax
                                stepSize: 2
                                value: Config.blurStrength
                                onMoved: function(v) {
                                    Config.setBlurStrength(Math.round(v));
                                }
                            }
                        }
                    }

                    // ── Papel de parede ───────────────────────────────
                    Column {
                        id: wallpaperPage
                        visible: settings.currentPage === "wallpaper"
                        width: parent.width
                        spacing: 14

                        Text {
                            text: I18n.tr("settings.wallpaperDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Column {
                            width: parent.width
                            spacing: 8

                            SectionTitle {
                                text: I18n.tr("settings.wallpaperDark")
                            }

                            Flow {
                                width: parent.width
                                spacing: 10

                                Repeater {
                                    model: settings.wallpapersForMode("dark")

                                    delegate: WallpaperCard {
                                        mode: "dark"
                                        path: modelData.path
                                        title: modelData.name
                                    }
                                }
                            }
                        }

                        Column {
                            width: parent.width
                            spacing: 8

                            SectionTitle {
                                text: I18n.tr("settings.wallpaperLight")
                            }

                            Flow {
                                width: parent.width
                                spacing: 10

                                Repeater {
                                    model: settings.wallpapersForMode("light")

                                    delegate: WallpaperCard {
                                        mode: "light"
                                        path: modelData.path
                                        title: modelData.name
                                    }
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            text: I18n.tr("settings.wallpaperHint")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            wrapMode: Text.WordWrap
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 8

                            BitButton {
                                kind: "outline"
                                icon: "sync"
                                label: I18n.tr("settings.wallpaperRefresh")
                                buttonHeight: 30
                                onClicked: settings.loadWallpapers()
                            }
                        }
                    }

                    // ── Display ────────────────────────────────────────
                    Column {
                        id: displayPage
                        visible: settings.currentPage === "display"
                        width: parent.width
                        spacing: 12

                        Text {
                            text: I18n.tr("settings.displayDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Text {
                            visible: settings.displayOutputList.length === 0
                            text: I18n.tr("settings.displayEmpty")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.bodySize
                            font.weight: Theme.bodyWeight
                        }

                        Column {
                            visible: settings.displayOutputList.length > 0
                            width: parent.width
                            spacing: 8

                            SectionTitle {
                                text: I18n.tr("settings.displayArrangement")
                            }

                            Text {
                                text: I18n.tr("settings.displayArrangementDesc")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                                wrapMode: Text.WordWrap
                                width: parent.width
                            }

                            DisplayArrangement {
                                width: parent.width
                                outputs: settings.displayOutputList
                                focusedOutput: settings.niri ? String(settings.niri.focusedOutput || "") : ""
                                onArrangeRequested: function(spec) {
                                    settings.applyDisplayArrangement(spec);
                                }
                            }

                            RowLayout {
                                width: parent.width
                                spacing: 6

                                BitChip {
                                    label: I18n.tr("settings.displayArrangeAuto")
                                    chipHeight: 28
                                    onClicked: settings.applyDisplayPreset("auto")
                                }

                                BitChip {
                                    label: I18n.tr("settings.displayArrangeHorizontal")
                                    chipHeight: 28
                                    onClicked: settings.applyDisplayPreset("horizontal")
                                }

                                BitChip {
                                    label: I18n.tr("settings.displayArrangeVertical")
                                    chipHeight: 28
                                    onClicked: settings.applyDisplayPreset("vertical")
                                }
                            }

                            Text {
                                text: I18n.tr("settings.displayArrangementHint")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                                wrapMode: Text.WordWrap
                                width: parent.width
                            }

                            Rectangle {
                                width: parent.width
                                height: 1
                                color: Theme.separator
                                opacity: 0.7
                            }
                        }

                        Repeater {
                            model: settings.displayOutputList

                            delegate: Rectangle {
                                id: displayCard
                                property var outData: modelData
                                readonly property var resOptions: settings.resolutionOptions(outData)
                                readonly property var refreshOpts: settings.refreshOptions(outData)
                                readonly property bool isFocused: settings.niri
                                    && String(settings.niri.focusedOutput || "") === String(outData.name)

                                width: parent.width
                                height: displayCardCol.implicitHeight + 28
                                radius: Theme.radiusLg
                                color: Theme.withAlpha(Theme.bgHigh, 0.35)
                                border.width: 1
                                border.color: Theme.withAlpha(Theme.outline, 0.55)

                                Column {
                                    id: displayCardCol
                                    x: 14
                                    y: 14
                                    width: parent.width - 28
                                    spacing: 12

                                    RowLayout {
                                        width: parent.width
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 34
                                            Layout.preferredHeight: 34
                                            radius: Theme.radiusMd
                                            color: Theme.withAlpha(Theme.accent, 0.14)

                                            BitIcon {
                                                anchors.centerIn: parent
                                                name: "display"
                                                size: 18
                                                color: Theme.accent
                                            }
                                        }

                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                text: displayCard.outData.name
                                                color: Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.bodyStrongSize
                                                font.weight: Theme.bodyStrongWeight
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                            }

                                            Text {
                                                text: settings.outputSubtitle(displayCard.outData)
                                                color: Theme.textSecondary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.captionSize
                                                font.weight: Theme.captionWeight
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                            }
                                        }

                                        Rectangle {
                                            visible: displayCard.isFocused
                                            implicitWidth: activeLabel.implicitWidth + 16
                                            implicitHeight: 22
                                            radius: 11
                                            color: Theme.accentContainer
                                            border.width: 1
                                            border.color: Theme.tabActiveBorder

                                            Text {
                                                id: activeLabel
                                                anchors.centerIn: parent
                                                text: I18n.tr("settings.displayActive")
                                                color: Theme.accentContainerText
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.captionSize
                                                font.weight: Theme.captionStrongWeight
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 1
                                        color: Theme.separator
                                        opacity: 0.7
                                    }

                                    Column {
                                        width: parent.width
                                        spacing: 6

                                        SectionTitle {
                                            text: I18n.tr("settings.displayResolution")
                                        }

                                        BitSelect {
                                            width: parent.width
                                            options: displayCard.resOptions
                                            selectedValue: displayCard.outData.resKey
                                            valueLabel: displayCard.outData.resLabel
                                            onSelected: function(value) {
                                                settings.selectResolution(displayCard.outData, String(value));
                                            }
                                        }
                                    }

                                    Column {
                                        visible: displayCard.refreshOpts.length > 1
                                        width: parent.width
                                        spacing: 6

                                        SectionTitle {
                                            text: I18n.tr("settings.displayRefresh")
                                        }

                                        Flow {
                                            width: parent.width
                                            spacing: 6

                                            Repeater {
                                                model: displayCard.refreshOpts

                                                delegate: BitChip {
                                                    label: modelData.label
                                                    selected: String(modelData.value) === String(displayCard.outData.modeValue)
                                                    chipHeight: 28
                                                    onClicked: settings.runDisplaySet(
                                                        displayCard.outData.name, "mode", modelData.value)
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 1
                                        color: Theme.separator
                                        opacity: 0.7
                                    }

                                    Column {
                                        width: parent.width
                                        spacing: 6

                                        RowLayout {
                                            width: parent.width
                                            spacing: 8

                                            SectionTitle {
                                                Layout.fillWidth: true
                                                text: I18n.tr("settings.displayScale")
                                            }

                                            Text {
                                                text: String(settings.pendingScaleOutput === displayCard.outData.name
                                                    ? settings.pendingScalePct
                                                    : displayCard.outData.scalePct) + "%"
                                                color: Theme.accent
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.compactStrongSize
                                                font.weight: Theme.compactStrongWeight
                                            }
                                        }

                                        BitSlider {
                                            width: parent.width
                                            from: 75
                                            to: 300
                                            stepSize: 5
                                            value: settings.pendingScaleOutput === displayCard.outData.name
                                                ? settings.pendingScalePct
                                                : displayCard.outData.scalePct
                                            onMoved: function(v) {
                                                settings.requestDisplayScale(displayCard.outData.name, v);
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 1
                                        color: Theme.separator
                                        opacity: 0.7
                                    }

                                    Column {
                                        width: parent.width
                                        spacing: 6

                                        SectionTitle {
                                            text: I18n.tr("settings.displayOrientation")
                                        }

                                        Flow {
                                            width: parent.width
                                            spacing: 6

                                            Repeater {
                                                model: [
                                                    { "label": "0°", "value": "normal" },
                                                    { "label": "90°", "value": "90" },
                                                    { "label": "180°", "value": "180" },
                                                    { "label": "270°", "value": "270" }
                                                ]

                                                delegate: BitChip {
                                                    label: modelData.label
                                                    selected: displayCard.outData.transform === modelData.value
                                                    chipHeight: 28
                                                    onClicked: settings.runDisplaySet(
                                                        displayCard.outData.name, "transform", modelData.value)
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        visible: displayCard.outData.vrrSupported
                                        width: parent.width
                                        spacing: 12

                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                text: I18n.tr("settings.displayVrr")
                                                color: Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.bodyStrongSize
                                                font.weight: Theme.bodyStrongWeight
                                            }

                                            Text {
                                                text: I18n.tr("settings.displayVrrDesc")
                                                color: Theme.textSecondary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.captionSize
                                                font.weight: Theme.captionWeight
                                                wrapMode: Text.WordWrap
                                                width: parent.width
                                            }
                                        }

                                        BitSwitch {
                                            checked: displayCard.outData.vrrEnabled
                                            onToggled: function(value) {
                                                settings.runDisplaySet(
                                                    displayCard.outData.name, "vrr", value ? "on" : "off");
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: settings.displayOutputList.length > 0
                            text: I18n.tr("settings.displayHint")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }
                    }

                    // ── Barra e abas ───────────────────────────────────
                    Column {
                        visible: settings.currentPage === "bar"
                        width: parent.width
                        spacing: 14

                        SectionTitle {
                            text: I18n.tr("settings.sectionBarLayout")
                        }

                        Column {
                            width: parent.width
                            spacing: 8

                            RowLayout {
                                width: parent.width
                                spacing: 8

                                Column {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        text: I18n.tr("settings.wideColumn")
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.bodyStrongSize
                                        font.weight: Theme.bodyStrongWeight
                                    }

                                    Text {
                                        text: I18n.tr("settings.wideColumnDesc")
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionWeight
                                        wrapMode: Text.WordWrap
                                        width: parent.width
                                    }
                                }

                                Text {
                                    text: String(Config.wideColumnPercent) + "%"
                                    color: Theme.accent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.weightSemibold
                                }
                            }

                            BitSlider {
                                width: parent.width
                                from: Config.wideColumnPercentMin
                                to: Config.wideColumnPercentMax
                                stepSize: 1
                                value: Config.wideColumnPercent
                                onMoved: function(v) {
                                    Config.setWideColumnPercent(Math.round(v));
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.separator
                            opacity: 0.7
                        }

                        SectionTitle {
                            text: I18n.tr("settings.sectionPinnedApps")
                        }

                        Column {
                            width: parent.width
                            spacing: 8

                            Text {
                                text: I18n.tr("settings.pins")
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.bodyStrongSize
                                font.weight: Theme.bodyStrongWeight
                            }

                            Text {
                                text: I18n.tr("settings.pinsDesc")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.captionSize
                                font.weight: Theme.captionWeight
                                wrapMode: Text.WordWrap
                                width: parent.width
                            }

                            Text {
                                visible: (Config.pinIds || []).length === 0
                                text: I18n.tr("settings.pinsEmpty")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.bodySize
                                font.weight: Theme.bodyWeight
                            }

                            Repeater {
                                model: Config.pinIds || []

                                delegate: Rectangle {
                                    id: pinRow
                                    width: parent.width
                                    height: 42
                                    radius: Theme.radiusMd
                                    color: Theme.withAlpha(Theme.bgHigh, 0.45)
                                    border.width: 1
                                    border.color: Theme.withAlpha(Theme.outline, 0.5)

                                    readonly property string iconSrc: settings.appIconSource(modelData)
                                    readonly property string fallback: {
                                        var n = settings.appName(modelData);
                                        return n.length > 0 ? n.charAt(0).toUpperCase() : "?";
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 6
                                        spacing: 10

                                        Item {
                                            Layout.preferredWidth: 20
                                            Layout.preferredHeight: 20

                                            Image {
                                                id: pinIcon
                                                anchors.fill: parent
                                                source: pinRow.iconSrc
                                                sourceSize.width: 40
                                                sourceSize.height: 40
                                                fillMode: Image.PreserveAspectFit
                                                smooth: true
                                                visible: pinRow.iconSrc.length > 0 && status === Image.Ready
                                            }

                                            BitIcon {
                                                anchors.centerIn: parent
                                                visible: !pinIcon.visible
                                                name: "pin"
                                                size: 16
                                                color: Theme.textSecondary
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: settings.appName(modelData)
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.compactStrongSize
                                            font.weight: Theme.compactStrongWeight
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        IconButton {
                                            icon: "pin-off"
                                            iconSize: 15
                                            buttonSize: 28
                                            destructive: true
                                            accessibleName: I18n.tr("settings.removePin")
                                            onClicked: settings.removePin(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── OSD ────────────────────────────────────────────
                    Column {
                        id: osdPage
                        visible: settings.currentPage === "osd"
                        width: parent.width
                        spacing: 12

                        SectionTitle {
                            text: I18n.tr("settings.sectionOsdDisplay")
                        }

                        Text {
                            text: I18n.tr("settings.osdDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Rectangle {
                            width: parent.width
                            height: osdCol.implicitHeight + 28
                            radius: Theme.radiusLg
                            color: Theme.withAlpha(Theme.bgHigh, 0.35)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.55)

                            Column {
                                id: osdCol
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 12

                                RowLayout {
                                    width: parent.width
                                    spacing: 12

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: I18n.tr("settings.osdPosition")
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.bodyStrongSize
                                            font.weight: Theme.bodyStrongWeight
                                        }

                                        Text {
                                            text: I18n.tr("settings.osdPositionDesc")
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.captionSize
                                            font.weight: Theme.captionWeight
                                            wrapMode: Text.WordWrap
                                            width: parent.width
                                        }
                                    }

                                    BitSelect {
                                        width: 190
                                        options: [
                                            { "label": I18n.tr("settings.osdPosBottomCenter"), "value": "bottom-center" },
                                            { "label": I18n.tr("settings.osdPosTopCenter"), "value": "top-center" },
                                            { "label": I18n.tr("settings.osdPosBottomRight"), "value": "bottom-right" },
                                            { "label": I18n.tr("settings.osdPosBottomLeft"), "value": "bottom-left" }
                                        ]
                                        selectedValue: Config.osdPosition
                                        valueLabel: settings.osdPositionLabel(Config.osdPosition)
                                        onSelected: function(value) {
                                            Config.setOsdPosition(String(value));
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 1
                                    color: Theme.separator
                                    opacity: 0.7
                                }

                                Column {
                                    width: parent.width
                                    spacing: 8

                                    RowLayout {
                                        width: parent.width
                                        spacing: 8

                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                text: I18n.tr("settings.osdDuration")
                                                color: Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.bodyStrongSize
                                                font.weight: Theme.bodyStrongWeight
                                            }

                                            Text {
                                                text: I18n.tr("settings.osdDurationDesc")
                                                color: Theme.textSecondary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.captionSize
                                                font.weight: Theme.captionWeight
                                                wrapMode: Text.WordWrap
                                                width: parent.width
                                            }
                                        }

                                        Text {
                                            text: String(Config.osdDurationMs) + " ms"
                                            color: Theme.accent
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.bodyStrongSize
                                            font.weight: Theme.weightSemibold
                                        }
                                    }

                                    BitSlider {
                                        width: parent.width
                                        from: Config.osdDurationMin
                                        to: Config.osdDurationMax
                                        stepSize: 100
                                        value: Config.osdDurationMs
                                        onMoved: function(v) {
                                            Config.setOsdDurationMs(Math.round(v));
                                        }
                                    }
                                }
                            }
                        }

                        SectionTitle {
                            text: I18n.tr("settings.sectionOsdTypes")
                        }

                        Rectangle {
                            width: parent.width
                            height: osdTypesCol.implicitHeight + 28
                            radius: Theme.radiusLg
                            color: Theme.withAlpha(Theme.bgHigh, 0.35)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.55)

                            Column {
                                id: osdTypesCol
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 12

                                Repeater {
                                    model: [
                                        { "kind": "volume", "title": I18n.tr("settings.osdShowVolume"), "desc": I18n.tr("settings.osdShowVolumeDesc") },
                                        { "kind": "mic", "title": I18n.tr("settings.osdShowMic"), "desc": I18n.tr("settings.osdShowMicDesc") },
                                        { "kind": "brightness", "title": I18n.tr("settings.osdShowBrightness"), "desc": I18n.tr("settings.osdShowBrightnessDesc") },
                                        { "kind": "keyboard", "title": I18n.tr("settings.osdShowKeyboard"), "desc": I18n.tr("settings.osdShowKeyboardDesc") },
                                        { "kind": "keepAwake", "title": I18n.tr("settings.osdShowKeepAwake"), "desc": I18n.tr("settings.osdShowKeepAwakeDesc") },
                                        { "kind": "color", "title": I18n.tr("settings.osdShowColor"), "desc": I18n.tr("settings.osdShowColorDesc") }
                                    ]

                                    delegate: RowLayout {
                                        width: parent.width
                                        spacing: 12

                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                text: modelData.title
                                                color: Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.bodyStrongSize
                                                font.weight: Theme.bodyStrongWeight
                                            }

                                            Text {
                                                text: modelData.desc
                                                color: Theme.textSecondary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.captionSize
                                                font.weight: Theme.captionWeight
                                                wrapMode: Text.WordWrap
                                                width: parent.width
                                            }
                                        }

                                        BitSwitch {
                                            checked: settings.osdKindEnabled(modelData.kind)
                                            onToggled: function(value) {
                                                Config.setOsdShow(modelData.kind, value);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── Launcher ───────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "launcher"
                        width: parent.width
                        spacing: 14

                        SectionTitle {
                            text: I18n.tr("settings.sectionLauncher")
                        }

                        Text {
                            text: I18n.tr("settings.launcherDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: I18n.tr("settings.launcherShowWebApps")
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.bodyStrongWeight
                                }

                                Text {
                                    text: I18n.tr("settings.launcherShowWebAppsDesc")
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }

                            BitSwitch {
                                checked: Config.showWebApps
                                onToggled: function(value) {
                                    Config.setShowWebApps(value);
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.separator
                            opacity: 0.7
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 8

                            SectionTitle {
                                Layout.fillWidth: true
                                text: I18n.tr("settings.sectionWebApps")
                            }

                            IconButton {
                                icon: "sync"
                                iconSize: 14
                                buttonSize: 26
                                accessibleName: I18n.tr("settings.webAppsRefresh")
                                onClicked: settings.loadWebApps()
                            }
                        }

                        Text {
                            text: I18n.tr("settings.webAppsDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Text {
                            visible: settings.webApps.length === 0
                            text: I18n.tr("settings.webAppsEmpty")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.bodySize
                            font.weight: Theme.bodyWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Repeater {
                            model: settings.webApps

                            delegate: Rectangle {
                                id: webAppRow
                                readonly property string iconSrc: settings.webIconSource(modelData)

                                width: parent.width
                                height: 52
                                radius: Theme.radiusMd
                                color: Theme.withAlpha(Theme.bgHigh, 0.45)
                                border.width: 1
                                border.color: Theme.withAlpha(Theme.outline, 0.5)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 6
                                    spacing: 10

                                    Item {
                                        Layout.preferredWidth: 28
                                        Layout.preferredHeight: 28

                                        Image {
                                            id: webIcon
                                            anchors.fill: parent
                                            source: webAppRow.iconSrc
                                            sourceSize.width: 56
                                            sourceSize.height: 56
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                            visible: webAppRow.iconSrc.length > 0 && status === Image.Ready
                                        }

                                        BitIcon {
                                            anchors.centerIn: parent
                                            visible: !webIcon.visible
                                            name: "globe"
                                            size: 18
                                            color: Theme.textSecondary
                                        }
                                    }

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            width: parent.width
                                            text: modelData ? String(modelData.name || modelData.id || "") : ""
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.compactStrongSize
                                            font.weight: Theme.compactStrongWeight
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        Text {
                                            width: parent.width
                                            text: (modelData && modelData.source === "bitcubo-web" ? "Bit Cubo Web" : "Chromium")
                                                + (modelData && modelData.url ? " · " + String(modelData.url) : "")
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.captionSize
                                            font.weight: Theme.captionWeight
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }
                                    }

                                    IconButton {
                                        icon: "window-new"
                                        iconSize: 15
                                        buttonSize: 28
                                        accessibleName: I18n.tr("settings.webAppOpen")
                                        onClicked: settings.openWebApp(modelData)
                                    }

                                    IconButton {
                                        icon: settings.isWebPinned(modelData) ? "pin-off" : "pin"
                                        iconSize: 15
                                        buttonSize: 28
                                        accessibleName: settings.isWebPinned(modelData)
                                            ? I18n.tr("actions.unpinFromBar")
                                            : I18n.tr("actions.pinToBar")
                                        onClicked: settings.toggleWebPin(modelData)
                                    }
                                }
                            }
                        }
                    }

                    // ── Notificações ───────────────────────────────────
                    Column {
                        visible: settings.currentPage === "notifications"
                        width: parent.width
                        spacing: 14

                        SectionTitle {
                            text: I18n.tr("settings.sectionNotificationPrefs")
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: I18n.tr("notifications.dnd")
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.bodyStrongWeight
                                }

                                Text {
                                    text: I18n.tr("settings.dndDesc")
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }

                            BitSwitch {
                                checked: Config.dnd
                                onToggled: function(value) {
                                    Config.setDnd(value);
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.separator
                            opacity: 0.7
                        }

                        SectionTitle {
                            text: I18n.tr("settings.sectionNotificationHistory")
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            Text {
                                Layout.fillWidth: true
                                text: I18n.tr("settings.notificationsCount", Notifier.count)
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.bodySize
                                font.weight: Theme.bodyWeight
                            }

                            BitButton {
                                kind: "tonal"
                                icon: "delete"
                                label: I18n.tr("notifications.clearAll")
                                buttonHeight: 32
                                enabled: Notifier.count > 0
                                onClicked: Notifier.dismissAll()
                            }
                        }
                    }

                    // ── Atualizações ───────────────────────────────────
                    Column {
                        visible: settings.currentPage === "updates"
                        width: parent.width
                        spacing: 12

                        SectionTitle {
                            text: I18n.tr("settings.sectionSystemImage")
                        }

                        Text {
                            text: I18n.tr("settings.updatesDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Rectangle {
                            width: parent.width
                            height: updatesCol.implicitHeight + 24
                            radius: Theme.radiusLg
                            color: Theme.withAlpha(Theme.bgHigh, 0.35)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.55)

                            Column {
                                id: updatesCol
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 10

                                RowLayout {
                                    width: parent.width
                                    spacing: 10

                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.tr("updates.current")
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactSize
                                        font.weight: Theme.compactWeight
                                    }

                                    Text {
                                        text: Updates.installedVersion
                                        color: Theme.textPrimary
                                        font.family: Theme.monoFamily
                                        font.pixelSize: Theme.captionStrongSize
                                        font.weight: Theme.captionStrongWeight
                                        elide: Text.ElideMiddle
                                        maximumLineCount: 1
                                    }
                                }

                                RowLayout {
                                    visible: Updates.staged
                                    width: parent.width
                                    spacing: 10

                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.tr("updates.staged")
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactSize
                                        font.weight: Theme.compactWeight
                                    }

                                    Text {
                                        text: Updates.stagedVersion
                                        color: Theme.gold
                                        font.family: Theme.monoFamily
                                        font.pixelSize: Theme.captionStrongSize
                                        font.weight: Theme.captionStrongWeight
                                        elide: Text.ElideMiddle
                                        maximumLineCount: 1
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 1
                                    color: Theme.separator
                                    opacity: 0.8
                                }

                                // Status em repouso / verificação
                                Text {
                                    width: parent.width
                                    visible: !Updates.applying
                                    text: {
                                        if (Updates.checking)
                                            return I18n.tr("updates.checking");
                                        if (Updates.errorText.length > 0)
                                            return Updates.errorText;
                                        if (Updates.checked) {
                                            if (Updates.updateAvailable)
                                                return I18n.tr("updates.available", Updates.latestVersion);
                                            return I18n.tr("updates.latest");
                                        }
                                        if (Updates.readyToApply)
                                            return I18n.tr("updates.updateReady");
                                        return I18n.tr("updates.idle");
                                    }
                                    color: Updates.errorText.length > 0
                                        ? Theme.error
                                        : (Updates.checking
                                            ? Theme.textSecondary
                                            : ((Updates.updateAvailable || Updates.readyToApply)
                                                ? Theme.gold
                                                : (Updates.checked ? Theme.success : Theme.textSecondary)))
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.compactStrongSize
                                    font.weight: Theme.compactStrongWeight
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }

                                // Progresso da aplicação (uupd via journal)
                                Column {
                                    visible: Updates.applying
                                    width: parent.width
                                    spacing: 8

                                    RowLayout {
                                        width: parent.width
                                        spacing: 8

                                        Text {
                                            Layout.fillWidth: true
                                            text: Updates.stageText.length > 0
                                                ? Updates.stageText
                                                : I18n.tr("updates.starting")
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.compactStrongSize
                                            font.weight: Theme.compactStrongWeight
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        Text {
                                            visible: !Updates.progressIndeterminate
                                            text: String(Math.round(Updates.progress)) + "%"
                                            color: Theme.accent
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.compactStrongSize
                                            font.weight: Theme.compactStrongWeight
                                        }
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 5
                                        radius: 2.5
                                        color: Theme.withAlpha(Theme.textSecondary, 0.22)
                                        clip: true

                                        Rectangle {
                                            height: parent.height
                                            radius: parent.radius
                                            width: Updates.progressIndeterminate
                                                ? parent.width * 0.32
                                                : parent.width * Math.max(0, Math.min(1, Updates.progress / 100))
                                            color: Theme.accent

                                            Behavior on width {
                                                NumberAnimation {
                                                    duration: Theme.effectiveDurBase
                                                    easing.type: Easing.BezierSpline
                                                    easing.bezierCurve: Theme.curveStandard
                                                }
                                            }
                                        }
                                    }
                                }

                                // Detalhes/erro (log curto do uupd)
                                Text {
                                    width: parent.width
                                    visible: Updates.logText.length > 0 && !Updates.applying
                                    text: Updates.logText
                                    color: Theme.textSecondary
                                    font.family: Theme.monoFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WrapAnywhere
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                }

                                RowLayout {
                                    width: parent.width
                                    spacing: 8

                                    BitButton {
                                        kind: "outline"
                                        icon: "sync"
                                        label: Updates.checking
                                            ? I18n.tr("updates.checking")
                                            : I18n.tr("updates.check")
                                        buttonHeight: 32
                                        enabled: !Updates.checking && !Updates.applying
                                        onClicked: Updates.checkForUpdates()
                                    }

                                    BitButton {
                                        kind: "primary"
                                        icon: "restart"
                                        label: Updates.applying
                                            ? I18n.tr("updates.updating")
                                            : I18n.tr("updates.updateNow")
                                        buttonHeight: 32
                                        enabled: !Updates.checking && !Updates.applying
                                        onClicked: Updates.startUpdate()
                                    }
                                }
                            }
                        }

                        // Próximo passo após preparar a imagem
                        Rectangle {
                            visible: Updates.readyToApply && !Updates.applying
                            width: parent.width
                            height: postCol.implicitHeight + 24
                            radius: Theme.radiusLg
                            color: Theme.withAlpha(Theme.accent, 0.10)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.accent, 0.35)

                            Column {
                                id: postCol
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 8

                                RowLayout {
                                    width: parent.width
                                    spacing: 8

                                    BitIcon {
                                        name: "restart"
                                        size: 18
                                        color: Theme.accent
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.tr("updates.updateReady")
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactStrongSize
                                        font.weight: Theme.compactStrongWeight
                                        wrapMode: Text.WordWrap
                                    }
                                }

                                Text {
                                    visible: Updates.postActionSeconds > 0
                                    width: parent.width
                                    text: Updates.postUpdateAction === "poweroff"
                                        ? I18n.tr("updates.postPoweroff", Updates.postActionSeconds)
                                        : I18n.tr("updates.postReboot", Updates.postActionSeconds)
                                    color: Theme.gold
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.compactStrongSize
                                    font.weight: Theme.compactStrongWeight
                                }

                                RowLayout {
                                    width: parent.width
                                    spacing: 8

                                    BitButton {
                                        visible: Updates.postActionSeconds <= 0
                                        kind: "primary"
                                        icon: "restart"
                                        label: I18n.tr("updates.rebootNow")
                                        buttonHeight: 32
                                        onClicked: Updates.choosePostAction("reboot")
                                    }

                                    BitButton {
                                        visible: Updates.postActionSeconds <= 0
                                        kind: "outline"
                                        icon: "power"
                                        label: I18n.tr("updates.powerOffNow")
                                        buttonHeight: 32
                                        onClicked: Updates.choosePostAction("poweroff")
                                    }

                                    BitButton {
                                        visible: Updates.postActionSeconds > 0
                                        kind: "outline"
                                        label: I18n.tr("controlCenter.cancel")
                                        buttonHeight: 32
                                        onClicked: Updates.cancelPostAction()
                                    }
                                }
                            }
                        }

                        Text {
                            text: I18n.tr("updates.applyNote")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }
                    }

                    // ── Teclado (layouts xkb do niri) ──────────────────
                    Column {
                        visible: settings.currentPage === "keyboard"
                        width: parent.width
                        spacing: 14

                        SectionTitle {
                            text: I18n.tr("settings.sectionKeyboardLayouts")
                        }

                        Text {
                            text: I18n.tr("settings.keyboardDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Text {
                            text: I18n.tr("settings.keyboardLayoutSet")
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.bodyStrongSize
                            font.weight: Theme.bodyStrongWeight
                        }

                        Column {
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: settings.keyboardLayoutOptions

                                delegate: Rectangle {
                                    id: kbdOption
                                    property bool selected: modelData.value === settings.keyboardLayoutCodes()
                                    width: parent.width
                                    height: kbdOptionCol.implicitHeight + 20
                                    radius: Theme.radiusMd
                                    color: selected
                                        ? Theme.accentContainer
                                        : (kbdOptionMouse.containsMouse ? Theme.hoverBg : Theme.withAlpha(Theme.bgHigh, 0.35))
                                    border.width: 1
                                    border.color: selected
                                        ? Theme.tabActiveBorder
                                        : Theme.withAlpha(Theme.outline, 0.5)

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Theme.effectiveDurFast
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Theme.curveStandard
                                        }
                                    }

                                    Column {
                                        id: kbdOptionCol
                                        x: 14
                                        y: 10
                                        width: parent.width - 28
                                        spacing: 2

                                        RowLayout {
                                            width: parent.width
                                            spacing: 8

                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.label
                                                color: kbdOption.selected ? Theme.accentContainerText : Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.bodyStrongSize
                                                font.weight: Theme.bodyStrongWeight
                                            }

                                            BitIcon {
                                                visible: kbdOption.selected
                                                name: "check"
                                                size: 16
                                                color: Theme.accentContainerText
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: modelData.desc
                                            color: kbdOption.selected
                                                ? Theme.withAlpha(Theme.accentContainerText, 0.78)
                                                : Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.captionSize
                                            font.weight: Theme.captionWeight
                                            wrapMode: Text.WordWrap
                                        }
                                    }

                                    MouseArea {
                                        id: kbdOptionMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: settings.setKeyboardLayouts(modelData.value)
                                    }
                                }
                            }
                        }

                        SectionTitle {
                            text: I18n.tr("settings.keyboardActive")
                        }

                        Flow {
                            visible: settings.keyboardLayoutNames.length > 0
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: settings.keyboardLayoutNames

                                delegate: BitChip {
                                    label: String(modelData)
                                    selected: index === settings.keyboardLayoutIndex
                                    chipHeight: 28
                                    onClicked: settings.selectKeyboardLayout(index)
                                }
                            }
                        }

                        Text {
                            visible: settings.keyboardLayoutNames.length === 0
                            text: I18n.tr("settings.keyboardLayoutsEmpty")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.bodySize
                            font.weight: Theme.bodyWeight
                        }

                        Text {
                            text: I18n.tr("settings.keyboardHint")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }
                    }

                    // ── Wi-Fi ──────────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "wifi"
                        width: parent.width
                        spacing: 14

                        SectionTitle {
                            text: I18n.tr("settings.sectionWifi")
                        }

                        Text {
                            text: I18n.tr("settings.wifiDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            BitIcon {
                                name: SystemStatus.wifiEnabled
                                    ? (SystemStatus.connectedWifi ? SystemStatus.connectedWifiIcon : "wifi")
                                    : "wifi-off"
                                size: 20
                                color: SystemStatus.wifiEnabled ? Theme.accent : Theme.textSecondary
                            }

                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: I18n.tr("settings.wifi")
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.bodyStrongWeight
                                }

                                Text {
                                    text: !SystemStatus.wifiAvailable
                                        ? I18n.tr("settings.wifiUnavailable")
                                        : (!SystemStatus.wifiEnabled
                                            ? I18n.tr("settings.wifiOff")
                                            : (SystemStatus.netSummary.connected && SystemStatus.netSummary.type === "wifi"
                                                ? SystemStatus.netSummary.name
                                                : I18n.tr("controlCenter.disconnected")))
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    width: parent.width
                                }
                            }

                            BitSwitch {
                                enabled: SystemStatus.wifiAvailable
                                checked: SystemStatus.wifiEnabled
                                onToggled: function(value) {
                                    if (value === SystemStatus.wifiEnabled)
                                        return;
                                    SystemStatus.toggleWifi();
                                    if (!value)
                                        settings.cancelWifiPrompt();
                                    Qt.callLater(function() {
                                        settings.syncNetworkScanning();
                                    });
                                }
                            }
                        }

                        Text {
                            visible: SystemStatus.wifiAvailable && SystemStatus.wifiEnabled
                            text: SystemStatus.wifiDevice && SystemStatus.wifiDevice.scannerEnabled === true
                                ? I18n.tr("controlCenter.scanning")
                                : I18n.tr("settings.wifiIdle")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                        }

                        Rectangle {
                            visible: SystemStatus.wifiAvailable && SystemStatus.wifiEnabled
                            width: parent.width
                            height: wifiSettingsCol.implicitHeight + 24
                            radius: Theme.radiusLg
                            color: Theme.withAlpha(Theme.bgHigh, 0.35)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.55)

                            Column {
                                id: wifiSettingsCol
                                x: 14
                                y: 12
                                width: parent.width - 28
                                spacing: 8

                                // Prompt de senha
                                Column {
                                    visible: settings.wifiPromptTarget !== null
                                    width: parent.width
                                    spacing: 6

                                    Text {
                                        width: parent.width
                                        text: I18n.tr("controlCenter.connectTo", settings.wifiPromptTarget ? String(settings.wifiPromptTarget.name || "") : "")
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactStrongSize
                                        font.weight: Theme.compactStrongWeight
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 36
                                        radius: Theme.radiusSm
                                        color: Theme.withAlpha(Theme.bgBase, 0.35)
                                        border.width: 1
                                        border.color: wifiSettingsPromptInput.activeFocus
                                            ? Theme.accent
                                            : Theme.withAlpha(Theme.outline, 0.8)

                                        TextInput {
                                            id: wifiSettingsPromptInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            verticalAlignment: TextInput.AlignVCenter
                                            echoMode: TextInput.Password
                                            color: Theme.textPrimary
                                            selectionColor: Theme.accent
                                            selectedTextColor: Theme.accentOn
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.compactStrongSize
                                            font.weight: Theme.compactStrongWeight
                                            clip: true
                                            onTextEdited: settings.wifiPassword = text
                                            onAccepted: settings.submitWifiPassword()
                                            Keys.onEscapePressed: function(event) {
                                                settings.cancelWifiPrompt();
                                                event.accepted = true;
                                            }
                                        }

                                        Text {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: wifiSettingsPromptInput.text.length === 0
                                            text: I18n.tr("controlCenter.password")
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.compactSize
                                            font.weight: Theme.compactWeight
                                        }
                                    }

                                    Row {
                                        anchors.right: parent.right
                                        spacing: 6

                                        BitButton {
                                            kind: "outline"
                                            label: I18n.tr("controlCenter.cancel")
                                            buttonHeight: 30
                                            onClicked: settings.cancelWifiPrompt()
                                        }

                                        BitButton {
                                            kind: "primary"
                                            label: I18n.tr("controlCenter.connect")
                                            buttonHeight: 30
                                            enabled: settings.wifiPassword.length > 0
                                            onClicked: settings.submitWifiPassword()
                                        }
                                    }
                                }

                                // Lista de redes
                                Item {
                                    visible: settings.wifiPromptTarget === null
                                    width: parent.width
                                    height: {
                                        var n = SystemStatus.wifiNetworks.length;
                                        if (n === 0)
                                            return 44;
                                        return Math.min(252, n * 38);
                                    }

                                    ListView {
                                        id: wifiSettingsList
                                        anchors.fill: parent
                                        clip: true
                                        model: SystemStatus.wifiNetworks
                                        spacing: 0
                                        boundsBehavior: Flickable.StopAtBounds
                                        KineticScroll { flickable: wifiSettingsList }

                                        delegate: Rectangle {
                                            width: wifiSettingsList.width
                                            height: 38
                                            radius: 7
                                            color: wifiSettingsMouse.containsMouse ? Theme.hoverBg : "transparent"

                                            Behavior on color {
                                                ColorAnimation { duration: Theme.effectiveDurFast }
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 4
                                                anchors.rightMargin: 6
                                                spacing: 8

                                                BitIcon {
                                                    name: SystemStatus.wifiIconFor(modelData ? modelData.signalStrength : 0)
                                                    size: 17
                                                    color: modelData.connected === true
                                                        ? Theme.accent
                                                        : (modelData.stateChanging === true ? Theme.gold : Theme.textSecondary)
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData ? String(modelData.name || "") : ""
                                                    color: Theme.textPrimary
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.compactSize
                                                    font.weight: modelData && modelData.connected === true
                                                        ? Theme.compactStrongWeight
                                                        : Theme.compactWeight
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 1
                                                }

                                                Text {
                                                    visible: modelData && modelData.connected === true
                                                    text: I18n.tr("controlCenter.connected")
                                                    color: Theme.accent
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.captionSize
                                                    font.weight: Theme.captionStrongWeight
                                                }

                                                Text {
                                                    visible: modelData && modelData.stateChanging === true
                                                    text: I18n.tr("controlCenter.connecting")
                                                    color: Theme.textSecondary
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.captionSize
                                                    font.weight: Theme.captionWeight
                                                }

                                                BitIcon {
                                                    visible: modelData && modelData.stateChanging !== true
                                                        && modelData.connected !== true
                                                        && SystemStatus.wifiNeedsPassword(modelData)
                                                    name: "lock"
                                                    size: 13
                                                    color: Theme.textSecondary
                                                }
                                            }

                                            MouseArea {
                                                id: wifiSettingsMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: settings.connectNetwork(modelData)
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: SystemStatus.wifiNetworks.length === 0
                                        text: SystemStatus.wifiDevice && SystemStatus.wifiDevice.scannerEnabled === true
                                            ? I18n.tr("controlCenter.scanning")
                                            : I18n.tr("controlCenter.noNetworks")
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionWeight
                                    }
                                }
                            }
                        }
                    }

                    // ── Bluetooth ──────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "bluetooth"
                        width: parent.width
                        spacing: 14

                        SectionTitle {
                            text: I18n.tr("settings.sectionBluetooth")
                        }

                        Text {
                            text: I18n.tr("settings.bluetoothDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            BitIcon {
                                name: SystemStatus.btEnabled ? "bluetooth" : "bluetooth-off"
                                size: 20
                                color: SystemStatus.btEnabled ? Theme.accent : Theme.textSecondary
                            }

                            Column {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    text: I18n.tr("settings.bluetooth")
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: Theme.bodyStrongWeight
                                }

                                Text {
                                    width: parent.width
                                    text: !SystemStatus.btAvailable
                                        ? I18n.tr("settings.bluetoothUnavailable")
                                        : (SystemStatus.btEnabled
                                            ? I18n.tr("controlCenter.on")
                                            : I18n.tr("settings.bluetoothOff"))
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }

                            BitSwitch {
                                enabled: SystemStatus.btAvailable
                                checked: SystemStatus.btEnabled
                                onToggled: function(value) {
                                    if (value === SystemStatus.btEnabled)
                                        return;
                                    SystemStatus.toggleBluetooth();
                                    Qt.callLater(function() {
                                        settings.syncNetworkScanning();
                                    });
                                }
                            }
                        }

                        Text {
                            visible: SystemStatus.btAvailable && SystemStatus.btEnabled
                            text: SystemStatus.btAdapter && SystemStatus.btAdapter.discovering === true
                                ? I18n.tr("controlCenter.scanning")
                                : I18n.tr("settings.bluetoothIdle")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                        }

                        Rectangle {
                            visible: SystemStatus.btAvailable && SystemStatus.btEnabled
                            width: parent.width
                            height: btSettingsCol.implicitHeight + 24
                            radius: Theme.radiusLg
                            color: Theme.withAlpha(Theme.bgHigh, 0.35)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.55)

                            Column {
                                id: btSettingsCol
                                x: 14
                                y: 12
                                width: parent.width - 28
                                spacing: 8

                                Item {
                                    width: parent.width
                                    height: {
                                        var n = SystemStatus.btDevices.length;
                                        if (n === 0)
                                            return 44;
                                        return Math.min(252, n * 38);
                                    }

                                    ListView {
                                        id: btSettingsList
                                        anchors.fill: parent
                                        clip: true
                                        model: SystemStatus.btDevices
                                        spacing: 0
                                        boundsBehavior: Flickable.StopAtBounds
                                        KineticScroll { flickable: btSettingsList }

                                        delegate: Rectangle {
                                            width: btSettingsList.width
                                            height: 38
                                            radius: 7
                                            color: btSettingsMouse.containsMouse ? Theme.hoverBg : "transparent"

                                            Behavior on color {
                                                ColorAnimation { duration: Theme.effectiveDurFast }
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 4
                                                anchors.rightMargin: 6
                                                spacing: 8

                                                BitIcon {
                                                    name: "bluetooth"
                                                    size: 17
                                                    color: modelData.connected === true
                                                        ? Theme.accent
                                                        : (modelData.pairing === true ? Theme.gold : Theme.textSecondary)
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData
                                                        ? String(modelData.name || modelData.deviceName || modelData.address || "")
                                                        : ""
                                                    color: Theme.textPrimary
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.compactSize
                                                    font.weight: modelData && modelData.connected === true
                                                        ? Theme.compactStrongWeight
                                                        : Theme.compactWeight
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 1
                                                }

                                                Text {
                                                    visible: modelData && modelData.pairing === true
                                                    text: I18n.tr("controlCenter.pairing")
                                                    color: Theme.gold
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.captionSize
                                                    font.weight: Theme.captionStrongWeight
                                                }

                                                Text {
                                                    visible: modelData && modelData.pairing !== true && modelData.connected === true
                                                    text: I18n.tr("controlCenter.deviceConnected")
                                                    color: Theme.accent
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.captionSize
                                                    font.weight: Theme.captionStrongWeight
                                                }

                                                Text {
                                                    visible: modelData && modelData.pairing !== true && modelData.connected !== true
                                                        && (modelData.paired === true || modelData.bonded === true)
                                                    text: I18n.tr("controlCenter.paired")
                                                    color: Theme.textSecondary
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.captionSize
                                                    font.weight: Theme.captionWeight
                                                }
                                            }

                                            MouseArea {
                                                id: btSettingsMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: SystemStatus.activateBluetoothDevice(modelData)
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: SystemStatus.btDevices.length === 0
                                        text: SystemStatus.btAdapter && SystemStatus.btAdapter.discovering === true
                                            ? I18n.tr("controlCenter.scanning")
                                            : I18n.tr("controlCenter.noDevices")
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.captionSize
                                        font.weight: Theme.captionWeight
                                    }
                                }
                            }
                        }
                    }

                    // ── Atalhos ────────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "shortcuts"
                        width: parent.width
                        spacing: 14

                        Text {
                            text: I18n.tr("settings.shortcutsDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Repeater {
                            model: settings.shortcutGroups

                            delegate: Column {
                                width: parent.width
                                spacing: 6

                                SectionTitle {
                                    text: modelData.label
                                }

                                Repeater {
                                    model: modelData.items

                                    delegate: RowLayout {
                                        width: parent.width
                                        height: 36
                                        spacing: 10

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.label
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.bodySize
                                            font.weight: Theme.bodyWeight
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            color: Theme.withAlpha(Theme.bgHigh, 0.65)
                                            border.width: 1
                                            border.color: Theme.withAlpha(Theme.outline, 0.7)
                                            radius: 6
                                            implicitWidth: keyText.implicitWidth + 14
                                            implicitHeight: 24

                                            Text {
                                                id: keyText
                                                anchors.centerIn: parent
                                                text: modelData.keys
                                                color: Theme.textPrimary
                                                font.family: Theme.monoFamily
                                                font.pixelSize: Theme.captionSize
                                                font.weight: Theme.captionStrongWeight
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.separator
                            opacity: 0.7
                        }

                        SectionTitle {
                            text: I18n.tr("settings.sectionKeyboardLayouts")
                        }

                        Text {
                            text: I18n.tr("settings.keyboardLayoutsDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.captionSize
                            font.weight: Theme.captionWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Flow {
                            visible: settings.keyboardLayoutNames.length > 0
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: settings.keyboardLayoutNames

                                delegate: BitChip {
                                    label: String(modelData)
                                    selected: index === settings.keyboardLayoutIndex
                                    chipHeight: 28
                                    onClicked: settings.selectKeyboardLayout(index)
                                }
                            }
                        }

                        Text {
                            visible: settings.keyboardLayoutNames.length === 0
                            text: I18n.tr("settings.keyboardLayoutsEmpty")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.bodySize
                            font.weight: Theme.bodyWeight
                        }
                    }

                    // ── Sessão e bloqueio ──────────────────────────────
                    Column {
                        id: sessionPage
                        visible: settings.currentPage === "session"
                        width: parent.width
                        spacing: 12

                        SectionTitle {
                            text: I18n.tr("settings.sectionIdleLock")
                        }

                        Text {
                            text: I18n.tr("settings.sessionDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Rectangle {
                            width: parent.width
                            height: idleLockCol.implicitHeight + 28
                            radius: Theme.radiusLg
                            color: Theme.withAlpha(Theme.bgHigh, 0.35)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.55)

                            Column {
                                id: idleLockCol
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 10

                                RowLayout {
                                    width: parent.width
                                    spacing: 12

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: I18n.tr("settings.idleLockTitle")
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.bodyStrongSize
                                            font.weight: Theme.bodyStrongWeight
                                        }

                                        Text {
                                            text: I18n.tr("settings.idleLockDesc")
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.captionSize
                                            font.weight: Theme.captionWeight
                                            wrapMode: Text.WordWrap
                                            width: parent.width
                                        }
                                    }

                                    Text {
                                        text: Config.idleLockMinutes > 0
                                            ? (Config.idleLockMinutes >= 60 && Config.idleLockMinutes % 60 === 0
                                                ? String(Config.idleLockMinutes / 60) + " h"
                                                : String(Config.idleLockMinutes) + " min")
                                            : I18n.tr("settings.idleNever")
                                        color: Config.idleLockMinutes > 0 ? Theme.accent : Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.bodyStrongSize
                                        font.weight: Theme.weightSemibold
                                    }
                                }

                                Row {
                                    spacing: 6

                                    BitChip {
                                        label: I18n.tr("settings.idleNever")
                                        selected: Config.idleLockMinutes === 0
                                        chipHeight: 28
                                        onClicked: Config.setIdleLockMinutes(0)
                                    }

                                    BitChip {
                                        label: "5 min"
                                        selected: Config.idleLockMinutes === 5
                                        chipHeight: 28
                                        onClicked: Config.setIdleLockMinutes(5)
                                    }

                                    BitChip {
                                        label: "10 min"
                                        selected: Config.idleLockMinutes === 10
                                        chipHeight: 28
                                        onClicked: Config.setIdleLockMinutes(10)
                                    }

                                    BitChip {
                                        label: "15 min"
                                        selected: Config.idleLockMinutes === 15
                                        chipHeight: 28
                                        onClicked: Config.setIdleLockMinutes(15)
                                    }

                                    BitChip {
                                        label: "30 min"
                                        selected: Config.idleLockMinutes === 30
                                        chipHeight: 28
                                        onClicked: Config.setIdleLockMinutes(30)
                                    }

                                    BitChip {
                                        label: "1 h"
                                        selected: Config.idleLockMinutes === 60
                                        chipHeight: 28
                                        onClicked: Config.setIdleLockMinutes(60)
                                    }
                                }

                                Text {
                                    visible: SystemStatus.keepAwake
                                    width: parent.width
                                    text: I18n.tr("settings.idlePausedByKeepAwake")
                                    color: Theme.gold
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionStrongWeight
                                    wrapMode: Text.WordWrap
                                }

                                Text {
                                    width: parent.width
                                    text: I18n.tr("settings.idleLockHint")
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }

                    // ── Terminal ───────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "terminal"
                        width: parent.width
                        spacing: 12

                        SectionTitle {
                            text: I18n.tr("settings.sectionTerminal")
                        }

                        Text {
                            text: I18n.tr("settings.terminalDesc")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.compactSize
                            font.weight: Theme.compactWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Rectangle {
                            width: parent.width
                            height: terminalCol.implicitHeight + 24
                            radius: Theme.radiusLg
                            color: Theme.withAlpha(Theme.bgHigh, 0.35)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.55)

                            Column {
                                id: terminalCol
                                x: 14
                                y: 14
                                width: parent.width - 28
                                spacing: 12

                                RowLayout {
                                    width: parent.width
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 34
                                        Layout.preferredHeight: 34
                                        radius: Theme.radiusMd
                                        color: Theme.withAlpha(Theme.accent, 0.14)

                                        BitIcon {
                                            anchors.centerIn: parent
                                            name: "terminal"
                                            size: 18
                                            color: Theme.accent
                                        }
                                    }

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: I18n.tr("settings.terminalThemeTitle")
                                            color: Theme.textPrimary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.bodyStrongSize
                                            font.weight: Theme.bodyStrongWeight
                                        }

                                        Text {
                                            text: I18n.tr("settings.terminalThemeDesc")
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.captionSize
                                            font.weight: Theme.captionWeight
                                            wrapMode: Text.WordWrap
                                            width: parent.width
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 1
                                    color: Theme.separator
                                    opacity: 0.8
                                }

                                Column {
                                    width: parent.width
                                    spacing: 8

                                    RowLayout {
                                        width: parent.width
                                        spacing: 8

                                        Column {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                text: I18n.tr("settings.terminalOpacity")
                                                color: Theme.textPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.bodyStrongSize
                                                font.weight: Theme.bodyStrongWeight
                                            }

                                            Text {
                                                text: I18n.tr("settings.terminalOpacityDesc")
                                                color: Theme.textSecondary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.captionSize
                                                font.weight: Theme.captionWeight
                                                wrapMode: Text.WordWrap
                                                width: parent.width
                                            }
                                        }

                                        Text {
                                            text: String(Config.terminalOpacity) + "%"
                                            color: Theme.accent
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.bodyStrongSize
                                            font.weight: Theme.weightSemibold
                                        }
                                    }

                                    BitSlider {
                                        width: parent.width
                                        from: Config.terminalOpacityMin
                                        to: Config.terminalOpacityMax
                                        stepSize: 5
                                        value: Config.terminalOpacity
                                        onMoved: function(v) {
                                            Config.setTerminalOpacity(Math.round(v));
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: I18n.tr("settings.terminalNote")
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    wrapMode: Text.WordWrap
                                }

                                RowLayout {
                                    width: parent.width
                                    spacing: 8

                                    BitButton {
                                        kind: "outline"
                                        icon: "sync"
                                        label: I18n.tr("settings.terminalReapply")
                                        buttonHeight: 32
                                        onClicked: Quickshell.execDetached([settings.shellCli, "sync-theme"])
                                    }
                                }
                            }
                        }
                    }

                    // ── Sobre ──────────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "about"
                        width: parent.width
                        spacing: 12

                        SectionTitle {
                            text: I18n.tr("settings.sectionAbout")
                        }

                        Text {
                            text: I18n.tr("settings.aboutTagline")
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.bodyStrongSize
                            font.weight: Theme.bodyStrongWeight
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }

                        Repeater {
                            model: [
                                { "label": I18n.tr("settings.aboutVersion"), "value": "0.1 (MVP preview)" },
                                { "label": I18n.tr("settings.aboutRuntime"), "value": I18n.tr("settings.aboutRuntimeValue") },
                                { "label": I18n.tr("settings.aboutCompositor"), "value": I18n.tr("settings.aboutCompositorValue") },
                                { "label": I18n.tr("settings.aboutConfig"), "value": Config.configPath }
                            ]

                            delegate: RowLayout {
                                width: parent.width
                                spacing: 12

                                Text {
                                    Layout.preferredWidth: 150
                                    text: modelData.label
                                    color: Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.compactSize
                                    font.weight: Theme.compactWeight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.value
                                    color: Theme.textPrimary
                                    font.family: modelData.label === I18n.tr("settings.aboutConfig") ? Theme.monoFamily : Theme.fontFamily
                                    font.pixelSize: Theme.compactStrongSize
                                    font.weight: Theme.compactStrongWeight
                                    elide: Text.ElideMiddle
                                    maximumLineCount: 1
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
