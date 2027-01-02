import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.SystemTray
import "../bitcubo-ui"

// Barra do Bit Cubo Shell (v0.2):
// vidro Lucid (blur via niri layer-rule no namespace bitcubo-shell-bar),
// launcher, workspace dots, pins, abas = colunas do workspace ativo do niri,
// ciclo de 3 modos, ações inline, drag reorder, menu de contexto, botão + e relógio.
PanelWindow {
    id: bar

    property var niri: null
    property string outputName: ""
    property var now: new Date()
    property var pinsViewItem: null
    property var trayMenu: null
    property int trayMenuX: 6
    property bool trayMenuVisible: false
    property bool trayMenuOpening: false
    property real trayMenuProgress: 0
    property var trayMenuStack: [] // pilha de submenus: { opener: QsMenuOpener, title }
    readonly property int trayMenuWidth: 236
    readonly property var trayItems: SystemTray.items ? SystemTray.items.values : []
    readonly property int trayCount: trayItems ? trayItems.length : 0
    readonly property bool trayInSubmenu: (bar.trayMenuStack || []).length > 0
    readonly property string trayMenuTitle: {
        var stack = bar.trayMenuStack || [];
        if (stack.length === 0)
            return "";
        return String(stack[stack.length - 1].title || "");
    }
    readonly property var trayMenuEntries: {
        var stack = bar.trayMenuStack || [];
        if (stack.length > 0) {
            var sub = stack[stack.length - 1].opener.children;
            return sub ? sub.values : [];
        }
        var rootChildren = trayMenuOpener.children;
        return rootChildren ? rootChildren.values : [];
    }

    signal launcherRequested()
    signal notificationsRequested()
    signal controlCenterRequested()
    property bool revealed: false
    property real revealOffset: 6

    // Drag reorder (pins e abas/colunas)
    property string dragKind: ""
    property string dragKey: ""
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragX: 0
    property bool dragActive: false
    property int dragStartIndex: -1
    property int dragCurrentIndex: -1

    // Menu de contexto
    property string menuKind: ""
    property var menuTarget: null
    property bool menuVisible: false
    property bool menuOpening: false
    property real menuProgress: 0
    property real menuX: 8
    readonly property int menuWidth: 236

    WlrLayershell.namespace: "bitcubo-shell-bar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true }
    margins { top: 0; left: 0; right: 0 }
    implicitHeight: Theme.barHeight
    exclusiveZone: Theme.barHeight
    color: "transparent"
    focusable: false

    readonly property string webCli: Quickshell.env("BITCUBO_WEB_CLI") || "bitcubo-web"
    // Janelas do Bit Cubo Web (app_id -> metadados/favicon), atualizadas pelo
    // CLI enquanto houver abas web; o host CEF grava o favicon em PNG no cache.
    property var webWindowMap: ({})
    property string webInstallName: ""
    property bool webInstallBusy: false
    readonly property bool hasWebTabs: {
        var cols = bar.columns || [];
        for (var i = 0; i < cols.length; i++) {
            if (String(cols[i].appId || "").indexOf("bitcubo-web") === 0)
                return true;
        }
        return false;
    }
    // Ícones neutros da barra usam textPrimary (contraste sólido no vidro claro);
    // estados ativos usam accent no dark e info (teal mais escuro) no light.
    readonly property color barIconIdle: Theme.textPrimary
    readonly property color barIconActive: Theme.dark ? Theme.accent : Theme.info

    // Inibe o idle na superfície desta barra enquanto o Manter acordado está ativo
    // (com várias saídas, cada barra contribui com um inibidor).
    IdleInhibitor {
        window: bar
        enabled: SystemStatus.keepAwake
    }

    readonly property string dateText: I18n.formatCompactDate(bar.now)
    readonly property var configuredPins: Config.pinIds

    readonly property var activeWorkspace: niri ? niri.activeWorkspaceFor(bar.outputName) : null
    readonly property var columns: niri ? niri.activeColumnsFor(bar.outputName) : []
    readonly property var workspaceDots: niri ? niri.workspaceDotsFor(bar.outputName) : []
    readonly property int dotCount: workspaceDots.length
    readonly property bool showDots: dotCount > 1
    readonly property int activeDotIndex: {
        var dots = bar.workspaceDots || [];
        for (var i = 0; i < dots.length; i++) {
            if (dots[i].active || dots[i].focused)
                return i;
        }
        return -1;
    }

    readonly property var otherWorkspaces: {
        var out = [];
        if (!bar.niri)
            return out;
        var current = bar.activeWorkspace;
        var list = bar.niri.workspaces || [];
        for (var i = 0; i < list.length; i++) {
            var ws = list[i];
            if (!current || String(ws.output || "") !== String(current.output || ""))
                continue;
            if (String(ws.id) === String(current.id))
                continue;
            out.push({ "id": ws.id, "idx": ws.idx, "name": ws.name });
        }
        out.sort(function(a, b) { return Number(a.idx) - Number(b.idx); });
        return out;
    }

    readonly property bool menuIsMax: {
        if (!menuTarget)
            return false;
        return menuTarget.fullscreen === true || menuTarget.edgeMax === true || menuTarget.columnMax === true;
    }

    readonly property string menuTitle: {
        if (!menuTarget)
            return "";
        if (menuKind === "pin")
            return bar.appDisplayName(menuTarget.appId);
        var t = String(menuTarget.title || "");
        return t.length > 0 ? t : bar.appDisplayName(menuTarget.appId);
    }

    // Modelos estáveis: atualizados in-place para preservar delegates/animações.
    ListModel {
        id: tabsModel
    }

    ListModel {
        id: pinsModel
    }

    onConfiguredPinsChanged: bar.syncPinsModel()

    Component.onCompleted: {
        bar.syncPinsModel();
        bar.syncWebWatch();
    }

    onColumnsChanged: {
        bar.syncTabsModel();
        Qt.callLater(bar.revealFocusedTab);
        focusRevealTimer.restart();
    }

    onHasWebTabsChanged: {
        if (bar.hasWebTabs) {
            bar.syncWebWatch();
        } else {
            bar.webWindowMap = ({});
            bar.syncWebWatch();
        }
    }

    Behavior on revealOffset {
        NumberAnimation {
            duration: Theme.effectiveDurSlow
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curveDecelerate
        }
    }

    Behavior on menuProgress {
        NumberAnimation {
            duration: bar.menuOpening ? Theme.effectiveDurBase : Theme.effectiveDurFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: bar.menuOpening ? Theme.curveDecelerate : Theme.curveAccelerate
        }
    }

    Behavior on trayMenuProgress {
        NumberAnimation {
            duration: bar.trayMenuOpening ? Theme.effectiveDurBase : Theme.effectiveDurFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: bar.trayMenuOpening ? Theme.curveDecelerate : Theme.curveAccelerate
        }
    }

    Timer {
        interval: 40
        running: true
        repeat: false
        onTriggered: {
            bar.revealed = true;
            bar.revealOffset = 0;
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: bar.now = new Date()
    }

    Timer {
        id: webWatchRestart
        interval: 800
        repeat: false
        onTriggered: {
            if (bar.hasWebTabs && !webWatchProc.running)
                webWatchProc.running = true;
        }
    }

    // Stream de janelas do Bit Cubo Web: `bitcubo-web watch` imprime uma linha
    // JSON (compacta) sempre que título/URL/favicon/loading/progresso mudam.
    Process {
        id: webWatchProc
        command: [bar.webCli, "watch", "--interval-ms", "120"]
        stdout: SplitParser {
            onRead: function(line) {
                var text = String(line || "").trim();
                if (text.length > 0)
                    bar.applyWebWindows(text);
            }
        }
        onExited: function(exitCode) {
            if (bar.hasWebTabs)
                webWatchRestart.restart();
        }
    }

    Process {
        id: webInstallProc
        command: []
        stdout: StdioCollector {
            id: webInstallOut
            onStreamFinished: {}
        }
        stderr: StdioCollector {
            id: webInstallErr
            onStreamFinished: {}
        }
        onExited: function(exitCode) {
            var name = bar.webInstallName;
            if (exitCode === 0) {
                var installed = name;
                try {
                    var doc = JSON.parse(String(webInstallOut.text || "{}"));
                    if (doc && String(doc.name || "").length > 0)
                        installed = String(doc.name);
                } catch (e) {}
                bar.showWebInstallNotification(true, installed);
            } else {
                var raw = String(webInstallErr.text || "").trim();
                var lines = raw.split("\n");
                var detail = lines.length > 0 ? String(lines[lines.length - 1] || "") : "";
                bar.showWebInstallNotification(false, detail);
            }
            bar.webInstallBusy = false;
        }
    }

    Timer {
        id: focusRevealTimer
        interval: 210
        repeat: false
        onTriggered: bar.revealFocusedTab()
    }

    Timer {
        id: menuHideTimer
        interval: Math.max(120, Theme.effectiveDurFast + 30)
        repeat: false
        onTriggered: {
            if (bar.menuProgress <= 0.01)
                bar.dismissMenu();
        }
    }

    Timer {
        id: trayMenuHideTimer
        interval: Math.max(120, Theme.effectiveDurFast + 30)
        repeat: false
        onTriggered: {
            if (bar.trayMenuProgress <= 0.01)
                bar.dismissTrayMenu();
        }
    }

    NumberAnimation {
        id: tabScrollAnim
        target: tabsView
        property: "contentX"
        duration: Theme.effectiveDurMedium
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.curveStandard
    }

    // ── Abas: modelo ────────────────────────────────────────────────────

    function pinDefaultIcon(appId) {
        var e = bar.appEntry(appId);
        if (e && e.icon && String(e.icon).length > 0)
            return String(e.icon);
        var icons = {
            "dev.duxlabs.files": "system-file-manager",
            "kitty": "kitty",
            "bitcubo-web": "bitcubo-web"
        };
        return icons[appId] || appId;
    }

    function pinDefaultTitle(appId) {
        var e = bar.appEntry(appId);
        if (e && e.name && String(e.name).length > 0)
            return String(e.name);
        var names = { "bitcubo-web": "Bit Cubo Web" };
        return names[appId] || appId;
    }

    function syncPinsModel() {
        var ids = Config.pinIds || [];
        for (var i = pinsModel.count - 1; i >= 0; i--) {
            if (ids.indexOf(String(pinsModel.get(i).appId)) === -1)
                pinsModel.remove(i);
        }
        for (var pos = 0; pos < ids.length; pos++) {
            var appId = String(ids[pos]);
            var found = -1;
            for (var j = pos; j < pinsModel.count; j++) {
                if (String(pinsModel.get(j).appId) === appId) {
                    found = j;
                    break;
                }
            }
            var next = {
                "appId": appId,
                "icon": bar.pinDefaultIcon(appId),
                "title": bar.pinDefaultTitle(appId)
            };
            if (found === -1) {
                pinsModel.insert(pos, next);
            } else {
                if (found !== pos)
                    pinsModel.move(found, pos, 1);
                var row = pinsModel.get(pos);
                if (row.icon !== next.icon || row.title !== next.title)
                    pinsModel.set(pos, next);
            }
        }
    }

    function cycleIconFor(col) {
        // Glifos próximos dos usados no DMS (Material): view_column -> coluna,
        // open_in_full -> seta diagonal, width_normal -> colunas (restaurar).
        if (col.floating)
            return "expand";
        if (col.mode === "max")
            return "restore";
        if (col.mode === "wide")
            return "expand";
        return "column";
    }

    function cycleLabelFor(col) {
        if (col.floating)
            return I18n.tr("actions.maximize");
        if (col.mode === "max")
            return I18n.tr("actions.restore");
        if (col.mode === "wide")
            return I18n.tr("actions.maximize");
        return I18n.tr("actions.expandColumn", Config.wideColumnPercent);
    }

    function buildTabRow(col) {
        var st = col.state || ({});
        return {
            "key": String(col.key || ""),
            "appId": String(col.appId || ""),
            "title": String(col.title || ""),
            "count": Number(col.count || 1),
            "focused": col.focused === true,
            "floating": col.floating === true,
            "mode": String(col.mode || "normal"),
            "activeWindowId": col.activeWindowId,
            "cycleIcon": bar.cycleIconFor(col),
            "cycleLabel": bar.cycleLabelFor(col),
            "fullscreen": st.fullscreen === true,
            "edgeMax": st.edgeMax === true,
            "columnMax": st.columnMax === true,
            "wide": st.wide === true
        };
    }

    function tabRowDiffers(row, next) {
        return String(row.key) !== next.key
            || String(row.appId) !== next.appId
            || String(row.title) !== next.title
            || Number(row.count) !== next.count
            || (row.focused === true) !== next.focused
            || (row.floating === true) !== next.floating
            || String(row.mode) !== next.mode
            || String(row.activeWindowId) !== String(next.activeWindowId)
            || String(row.cycleIcon) !== next.cycleIcon
            || String(row.cycleLabel) !== next.cycleLabel
            || (row.fullscreen === true) !== next.fullscreen
            || (row.edgeMax === true) !== next.edgeMax
            || (row.columnMax === true) !== next.columnMax
            || (row.wide === true) !== next.wide;
    }

    function syncTabsModel() {
        var cols = bar.columns || [];
        for (var i = tabsModel.count - 1; i >= 0; i--) {
            var key = String(tabsModel.get(i).key);
            var exists = false;
            for (var k = 0; k < cols.length; k++) {
                if (String(cols[k].key) === key) {
                    exists = true;
                    break;
                }
            }
            if (!exists)
                tabsModel.remove(i);
        }
        for (var pos = 0; pos < cols.length; pos++) {
            var next = bar.buildTabRow(cols[pos]);
            var found = -1;
            for (var j = pos; j < tabsModel.count; j++) {
                if (String(tabsModel.get(j).key) === next.key) {
                    found = j;
                    break;
                }
            }
            if (found === -1) {
                tabsModel.insert(pos, next);
            } else {
                if (found !== pos)
                    tabsModel.move(found, pos, 1);
                var row = tabsModel.get(pos);
                if (bar.tabRowDiffers(row, next))
                    tabsModel.set(pos, next);
            }
        }
    }

    function revealFocusedTab() {
        var focusedIdx = -1;
        for (var i = 0; i < tabsModel.count; i++) {
            if (tabsModel.get(i).focused === true) {
                focusedIdx = i;
                break;
            }
        }
        if (focusedIdx < 0 || focusedIdx >= tabsView.count)
            return;
        var item = tabsView.itemAtIndex(focusedIdx);
        if (!item)
            return;
        var maxX = Math.max(0, tabsView.contentWidth - tabsView.width);
        var targetX = tabsView.contentX;
        var itemX = item.x;
        var itemW = item.width;
        if (itemX < tabsView.contentX)
            targetX = itemX;
        else if (itemX + itemW > tabsView.contentX + tabsView.width)
            targetX = itemX + itemW - tabsView.width;
        targetX = Math.max(0, Math.min(maxX, targetX));
        if (Math.abs(targetX - tabsView.contentX) < 0.5)
            return;
        if (Theme.reduceMotion) {
            tabsView.contentX = targetX;
            return;
        }
        tabScrollAnim.stop();
        tabScrollAnim.to = targetX;
        tabScrollAnim.start();
    }

    function cycleTarget(t) {
        if (!t || !bar.niri || t.activeWindowId === undefined || t.activeWindowId === null)
            return;
        bar.niri.cycleColumn({
            "activeWindowId": t.activeWindowId,
            "floating": t.floating === true,
            "state": {
                "fullscreen": t.fullscreen === true,
                "edgeMax": t.edgeMax === true,
                "columnMax": t.columnMax === true,
                "wide": t.wide === true
            }
        });
    }

    function cycleTabKey(key) {
        var idx = bar.modelIndexByKey("tab", key);
        if (idx < 0 || idx >= tabsModel.count)
            return;
        bar.cycleTarget(tabsModel.get(idx));
    }

    // ── Drag reorder ────────────────────────────────────────────────────

    function modelIndexByKey(kind, key) {
        var model = kind === "pin" ? pinsModel : tabsModel;
        var role = kind === "pin" ? "appId" : "key";
        for (var i = 0; i < model.count; i++) {
            if (String(model.get(i)[role]) === String(key))
                return i;
        }
        return -1;
    }

    function beginPress(kind, key, x, y) {
        bar.dragKind = String(kind);
        bar.dragKey = String(key);
        bar.dragStartX = x;
        bar.dragStartY = y;
        bar.dragX = x;
        bar.dragActive = false;
        bar.dragStartIndex = bar.modelIndexByKey(kind, key);
        bar.dragCurrentIndex = bar.dragStartIndex;
    }

    function updatePress(kind, key, x, y) {
        if (bar.dragKind !== kind || bar.dragKey !== String(key))
            return;
        bar.dragX = x;
        if (!bar.dragActive) {
            if (Math.abs(x - bar.dragStartX) < 5 && Math.abs(y - bar.dragStartY) < 5)
                return;
            if (kind === "tab") {
                var row0 = bar.modelIndexByKey("tab", key);
                var base0 = row0 >= 0 ? tabsModel.get(row0) : null;
                if (base0 && base0.floating)
                    return;
            }
            bar.dragActive = true;
            menuHideTimer.stop();
        }
        bar.moveDragToPointer(kind, x);
    }

    function moveDragToPointer(kind, pointerX) {
        var view = kind === "pin" ? bar.pinsViewItem : tabsView;
        if (!view)
            return;
        var model = kind === "pin" ? pinsModel : tabsModel;
        var current = bar.modelIndexByKey(kind, bar.dragKey);
        if (current < 0)
            return;
        var centers = [];
        for (var i = 0; i < view.count; i++) {
            var item = view.itemAtIndex(i);
            if (!item)
                continue;
            if (kind === "tab") {
                var row = tabsModel.get(i);
                if (!row || row.floating === true)
                    continue;
            }
            centers.push({ "index": i, "center": item.x + item.width / 2 });
        }
        if (centers.length === 0)
            return;
        var target = centers[0].index;
        for (var c = 0; c < centers.length; c++) {
            if (pointerX >= centers[c].center)
                target = centers[c].index;
        }
        if (target !== current) {
            model.move(current, target, 1);
            bar.dragCurrentIndex = target;
        }
    }

    function endPress(kind, key) {
        if (bar.dragKind !== kind || bar.dragKey !== String(key))
            return false;
        var wasActive = bar.dragActive;
        if (wasActive && kind === "tab") {
            var idx = bar.modelIndexByKey("tab", key);
            var row = idx >= 0 ? tabsModel.get(idx) : null;
            if (row && row.floating !== true && bar.niri && row.activeWindowId !== undefined && row.activeWindowId !== null)
                bar.niri.moveColumn(row.activeWindowId, idx);
        } else if (wasActive && kind === "pin") {
            var ids = [];
            for (var pi = 0; pi < pinsModel.count; pi++)
                ids.push(String(pinsModel.get(pi).appId));
            Config.setPins(ids);
        }
        bar.dragKind = "";
        bar.dragKey = "";
        bar.dragActive = false;
        bar.dragStartIndex = -1;
        bar.dragCurrentIndex = -1;
        return wasActive;
    }

    function cancelPress() {
        bar.dragKind = "";
        bar.dragKey = "";
        bar.dragActive = false;
        bar.dragStartIndex = -1;
        bar.dragCurrentIndex = -1;
    }

    // ── Menu de contexto ────────────────────────────────────────────────

    function showMenuAt(pointerX) {
        menuHideTimer.stop();
        menuX = Math.max(6, Math.min(Math.max(6, (bar.width || 1800) - menuWidth - 6), pointerX - 20));
        menuOpening = true;
        if (!menuVisible) {
            menuProgress = 0;
            menuVisible = true;
        }
        Qt.callLater(function() {
            bar.menuProgress = 1;
        });
    }

    function closeMenu() {
        if (!menuVisible && menuProgress <= 0)
            return;
        menuOpening = false;
        menuProgress = 0;
        menuHideTimer.restart();
    }

    function dismissMenu() {
        menuHideTimer.stop();
        menuVisible = false;
        menuOpening = false;
        menuProgress = 0;
        menuKind = "";
        menuTarget = null;
    }

    function openTabMenu(key, pointerX) {
        var idx = bar.modelIndexByKey("tab", key);
        if (idx < 0)
            return;
        var row = tabsModel.get(idx);
        bar.menuKind = "tab";
        bar.menuTarget = {
            "key": row.key,
            "appId": row.appId,
            "title": row.title,
            "floating": row.floating,
            "activeWindowId": row.activeWindowId,
            "mode": row.mode,
            "fullscreen": row.fullscreen,
            "edgeMax": row.edgeMax,
            "columnMax": row.columnMax,
            "wide": row.wide,
            "cycleIcon": row.cycleIcon,
            "cycleLabel": row.cycleLabel
        };
        bar.refreshWebWindows();
        bar.showMenuAt(pointerX);
    }

    function openPinMenu(appId, pointerX) {
        bar.menuKind = "pin";
        bar.menuTarget = { "appId": String(appId) };
        bar.showMenuAt(pointerX);
    }

    // ── Apps / desktop entries ──────────────────────────────────────────

    function appEntry(appId) {
        try {
            if (typeof DesktopEntries !== "undefined" && DesktopEntries.heuristicLookup)
                return DesktopEntries.heuristicLookup(String(appId || ""));
        } catch (e) {}
        return null;
    }

    function appDisplayName(appId) {
        var e = bar.appEntry(appId);
        var n = e && e.name ? String(e.name) : "";
        if (n.length > 0)
            return n;
        for (var i = 0; i < pinsModel.count; i++) {
            var row = pinsModel.get(i);
            if (row.appId === appId)
                return row.title || appId;
        }
        if (String(appId || "").indexOf("bitcubo-web") === 0)
            return "Bit Cubo Web";
        return String(appId || "?");
    }

    function localFileUrl(path) {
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

    function brandIconSource() {
        try {
            var p = Quickshell.iconPath("bitcubo-web", true);
            if (p && p.length > 0)
                return p;
        } catch (e) {}
        return "file:///usr/share/icons/hicolor/scalable/apps/bitcubo-web.svg";
    }

    function desktopIconSource(appId) {
        try {
            var e = bar.appEntry(appId);
            var icon = e && e.icon ? String(e.icon) : "";
            if (icon.length > 0) {
                var p = Quickshell.iconPath(icon, true);
                if (p && p.length > 0)
                    return p;
            }
            var p2 = Quickshell.iconPath(String(appId || ""), true);
            if (p2 && p2.length > 0)
                return p2;
        } catch (e) {}
        return "";
    }

    function appIconSource(appId) {
        var id = String(appId || "");
        var direct = bar.desktopIconSource(id);
        if (direct.length > 0)
            return direct;
        for (var i = 0; i < pinsModel.count; i++) {
            var row = pinsModel.get(i);
            if (row.appId === id && row.icon) {
                try {
                    var p3 = Quickshell.iconPath(String(row.icon), true);
                    if (p3 && p3.length > 0)
                        return p3;
                } catch (e2) {}
            }
        }
        if (id.indexOf("bitcubo-web") === 0)
            return bar.brandIconSource();
        return "";
    }

    function syncWebWatch() {
        if (bar.hasWebTabs) {
            if (!webWatchProc.running) {
                webWatchRestart.stop();
                webWatchProc.running = true;
            }
        } else {
            webWatchRestart.stop();
            if (webWatchProc.running)
                webWatchProc.running = false;
        }
    }

    function refreshWebWindows() {
        bar.syncWebWatch();
    }

    function applyWebWindows(raw) {
        var arr = [];
        try {
            var parsed = JSON.parse(String(raw || "[]"));
            if (Array.isArray(parsed))
                arr = parsed;
        } catch (e) {}
        var next = {};
        for (var i = 0; i < arr.length; i++) {
            var w = arr[i];
            if (!w)
                continue;
            var id = String(w.app_id || "");
            if (id.length === 0)
                continue;
            var prog = Number(w.progress);
            if (!isFinite(prog))
                prog = 0;
            next[id] = {
                "id": w.id,
                "url": String(w.url || ""),
                "title": String(w.title || ""),
                "favicon": String(w.favicon_path || ""),
                "appMode": w.app_mode === true,
                "loading": w.loading === true,
                "progress": Math.max(0, Math.min(1, prog))
            };
        }
        bar.webWindowMap = next;
    }

    function webWindowFor(appId) {
        var map = bar.webWindowMap || ({});
        return map[String(appId || "")] || null;
    }

    function isWebBrowserTab(appId) {
        var id = String(appId || "");
        return id.indexOf("bitcubo-web-browser-") === 0;
    }

    function canInstallWebTab(appId) {
        if (!bar.isWebBrowserTab(appId))
            return false;
        var w = bar.webWindowFor(appId);
        if (!w || w.appMode === true)
            return false;
        var url = String(w.url || "");
        return url.indexOf("http://") === 0 || url.indexOf("https://") === 0;
    }

    function webAppNameFor(appId) {
        var w = bar.webWindowFor(appId);
        if (!w)
            return "";
        var t = String(w.title || "").trim().replace(/\s+/g, " ");
        if (t.length > 0 && t.length <= 48)
            return t;
        return "";
    }

    function showWebInstallNotification(ok, detail) {
        var title = I18n.tr(ok ? "webapp.installedTitle" : "webapp.installFailedTitle");
        var body = ok
            ? I18n.tr("webapp.installedBody", detail)
            : I18n.tr("webapp.installFailedBody", detail.length > 0 ? detail : "bitcubo-web");
        Quickshell.execDetached(["notify-send", "-a", "Bit Cubo Web", "-i", "bitcubo-web", title, body]);
    }

    function installWebTab(appId) {
        if (bar.webInstallBusy || !bar.canInstallWebTab(appId))
            return;
        var id = String(appId || "");
        var w = bar.webWindowFor(id);
        var name = bar.webAppNameFor(id);
        var cmd = [bar.webCli, "install-window", id];
        if (name.length > 0)
            cmd.push("--name", name);
        cmd.push("--json");
        bar.webInstallName = name.length > 0 ? name : String(w && w.title ? w.title : "");
        bar.webInstallBusy = true;
        webInstallProc.command = cmd;
        webInstallProc.running = true;
    }

    // Ícone da aba: favicon do site (PNG em alta resolução gravado pelo host
    // CEF), com o ícone do app/instalado ou a marca Bit Cubo Web como fallback.
    function tabIconSource(appId) {
        var id = String(appId || "");
        var w = bar.webWindowFor(id);
        if (w && w.favicon.length > 0) {
            if (w.appMode) {
                var di = bar.desktopIconSource(id);
                if (di.length > 0)
                    return di;
            }
            return bar.localFileUrl(w.favicon);
        }
        return bar.appIconSource(id);
    }

    function launchApp(appId) {
        var e = bar.appEntry(appId);
        if (e) {
            try {
                if (typeof e.execute === "function") {
                    e.execute();
                    return;
                }
            } catch (err) {}
            if (e.command && String(e.command).length > 0) {
                Quickshell.execDetached(["sh", "-c", String(e.command)]);
                return;
            }
        }
        Quickshell.execDetached(["gtk-launch", String(appId)]);
    }

    function appIdsFor(appId) {
        var ids = [String(appId || "").toLowerCase()];
        var e = bar.appEntry(appId);
        if (e) {
            if (e.id)
                ids.push(String(e.id).replace(/\.desktop$/, "").toLowerCase());
            if (e.startupClass)
                ids.push(String(e.startupClass).toLowerCase());
        }
        if (appId === "bitcubo-web") {
            ids.push("bit cubo web", "chromium-browser", "bitcubo-web");
        }
        return ids;
    }

    function windowMatches(w, ids) {
        var appId = String(w && w.app_id ? w.app_id : "").toLowerCase();
        if (appId.length === 0)
            return false;
        for (var i = 0; i < ids.length; i++) {
            if (appId === ids[i])
                return true;
            if (appId.length > 8 && appId.slice(-8) === ".desktop" && appId.slice(0, -8) === ids[i])
                return true;
        }
        return false;
    }

    function windowForApp(appId) {
        if (!bar.niri)
            return null;
        var ids = bar.appIdsFor(appId);
        var list = bar.niri.windows || [];
        var best = null;
        var bestScore = -1;
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            if (!bar.windowMatches(w, ids))
                continue;
            var ts = w.focus_timestamp;
            var ft = ts ? (Number(ts.secs || 0) * 1e9 + Number(ts.nanos || 0)) : 0;
            var score = (w.is_focused ? 1e30 : 0) + ft;
            if (score > bestScore) {
                bestScore = score;
                best = w;
            }
        }
        return best;
    }

    function activatePin(appId) {
        var w = bar.windowForApp(appId);
        if (w && bar.niri) {
            bar.niri.focusWindow(w.id);
            return;
        }
        bar.launchApp(appId);
    }

    function openLauncher() {
        bar.launcherRequested();
    }

    function openTrayMenu(item, xRight) {
        if (!item)
            return;
        if (!item.hasMenu) {
            try {
                item.secondaryActivate();
            } catch (e) {}
            return;
        }
        var handle = item.menu;
        if (handle && typeof handle.updateLayout === "function") {
            try {
                handle.updateLayout();
            } catch (e) {}
        }
        trayMenuHideTimer.stop();
        bar.clearTraySubmenus();
        bar.trayMenu = handle;
        bar.trayMenuX = Math.max(6, Math.min(Math.max(6, (bar.width || 1800) - bar.trayMenuWidth - 6), Math.round(xRight) - bar.trayMenuWidth));
        bar.trayMenuOpening = true;
        if (!bar.trayMenuVisible) {
            bar.trayMenuProgress = 0;
            bar.trayMenuVisible = true;
        }
        Qt.callLater(function() {
            bar.trayMenuProgress = 1;
        });
    }

    function closeTrayMenu() {
        if (!bar.trayMenuVisible && bar.trayMenuProgress <= 0)
            return;
        bar.trayMenuOpening = false;
        bar.trayMenuProgress = 0;
        trayMenuHideTimer.restart();
    }

    function dismissTrayMenu() {
        trayMenuHideTimer.stop();
        bar.trayMenuVisible = false;
        bar.trayMenuOpening = false;
        bar.trayMenuProgress = 0;
        bar.trayMenu = null;
        bar.clearTraySubmenus();
    }

    function clearTraySubmenus() {
        var stack = bar.trayMenuStack || [];
        for (var i = 0; i < stack.length; i++) {
            try {
                stack[i].opener.destroy();
            } catch (e) {}
        }
        bar.trayMenuStack = [];
    }

    function openTraySubmenu(entry) {
        if (!entry || entry.hasChildren !== true)
            return;
        try {
            if (entry.menuHandle && typeof entry.menuHandle.updateLayout === "function")
                entry.menuHandle.updateLayout();
        } catch (e) {}
        var opener = traySubmenuComponent.createObject(bar, { "menu": entry });
        if (!opener)
            return;
        var stack = (bar.trayMenuStack || []).slice();
        stack.push({
            "opener": opener,
            "title": String(entry.text || "")
        });
        bar.trayMenuStack = stack;
    }

    function trayMenuBack() {
        var stack = (bar.trayMenuStack || []).slice();
        if (stack.length === 0)
            return;
        var popped = stack.pop();
        bar.trayMenuStack = stack;
        try {
            popped.opener.destroy();
        } catch (e) {}
    }

    function triggerTrayEntry(entry) {
        if (!entry || entry.isSeparator === true)
            return;
        if (entry.hasChildren === true) {
            bar.openTraySubmenu(entry);
            return;
        }
        bar.closeTrayMenu();
        try {
            entry.triggered();
        } catch (e) {}
    }

    function activateTrayItem(item, button, xRight, yBottom) {
        if (!item)
            return;
        if (button === Qt.RightButton) {
            bar.openTrayMenu(item, xRight, yBottom);
        } else if (button === Qt.MiddleButton) {
            try {
                item.secondaryActivate();
            } catch (e) {}
        } else if (item.onlyMenu && item.hasMenu) {
            bar.openTrayMenu(item, xRight, yBottom);
        } else {
            try {
                item.activate();
            } catch (e) {}
        }
    }

    function openNewTab() {
        Quickshell.execDetached([bar.webCli, "open", "chrome://newtab/"]);
    }

    // ── Componentes ─────────────────────────────────────────────────────

    component BarSeparator: Rectangle {
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: 1
        Layout.preferredHeight: 16
        color: Theme.separator
        opacity: 0.9
    }

    component WorkspaceDots: Item {
        id: dotsRoot

        implicitWidth: bar.dotCount > 0 ? (bar.dotCount * 22 - 2) : 0
        implicitHeight: 30
        Layout.alignment: Qt.AlignVCenter

        Row {
            id: dotsRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Repeater {
                model: bar.workspaceDots
                delegate: Item {
                    width: 20
                    height: 30
                    Accessible.name: I18n.tr("bar.workspace", modelData.idx)

                    Rectangle {
                        anchors.centerIn: parent
                        width: 6
                        height: 6
                        radius: 3
                        color: modelData.urgent === true ? Theme.gold : Theme.textSecondary
                        opacity: modelData.active ? 0.0 : (dotMouse.containsMouse ? 0.9 : 0.38)
                        scale: modelData.active ? 0.4 : (dotMouse.containsMouse ? 1.55 : 1.0)

                        Behavior on opacity {
                            NumberAnimation {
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
                    }

                    MouseArea {
                        id: dotMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.niri.focusWorkspace(modelData)
                    }
                }
            }
        }

        Rectangle {
            id: activePill
            visible: bar.activeDotIndex >= 0 && bar.dotCount > 0
            width: 18
            height: 6
            radius: 3
            y: (dotsRoot.height - height) / 2
            x: bar.activeDotIndex >= 0 ? bar.activeDotIndex * 22 + 1 : 1
            color: Theme.accent
            z: 1

            Behavior on x {
                NumberAnimation {
                    duration: Theme.effectiveDurMedium
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveEmphasized
                }
            }
            Behavior on color {
                ColorAnimation { duration: Theme.effectiveDurBase }
            }
        }
    }

    component PinItem: Item {
        id: pin

        required property string appId
        required property string icon
        required property string title

        readonly property var win: bar.windowForApp(pin.appId)
        readonly property string iconSrc: bar.appIconSource(pin.appId)
        readonly property real pixelRatio: {
            var s = bar.screen ? Number(bar.screen.devicePixelRatio) : 1.0;
            return (isFinite(s) && s > 0) ? s : 1.0;
        }
        readonly property string fallback: {
            var label = pin.title && pin.title.length > 0 ? pin.title : bar.appDisplayName(pin.appId);
            return label.length > 0 ? label.charAt(0).toUpperCase() : "?";
        }
        readonly property bool dragging: bar.dragActive && bar.dragKind === "pin" && bar.dragKey === pin.appId

        width: 30
        height: 30
        scale: dragging ? 1.08 : (pinMouse.pressed ? 0.92 : (pinMouse.containsMouse ? 1.06 : 1.0))
        opacity: dragging ? 0.82 : 1.0
        z: dragging ? 3 : 0

        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.effectiveDurFast }
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusSm
            color: pinMouse.containsMouse || pin.dragging
                ? Theme.hoverBg
                : (pin.win && pin.win.is_focused ? Theme.hoverBg : "transparent")

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectiveDurFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveStandard
                }
            }
        }

        Image {
            id: pinImg
            anchors.centerIn: parent
            width: 18
            height: 18
            source: pin.iconSrc
            sourceSize.width: Math.ceil(18 * pin.pixelRatio)
            sourceSize.height: Math.ceil(18 * pin.pixelRatio)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            visible: pin.iconSrc.length > 0 && status === Image.Ready
        }

        Rectangle {
            visible: !pinImg.visible
            anchors.centerIn: parent
            width: 20
            height: 20
            radius: 6
            color: pin.win && pin.win.is_focused ? Theme.accentContainer : Theme.bgHighest

            Behavior on color {
                ColorAnimation { duration: Theme.effectiveDurBase }
            }

            Text {
                anchors.centerIn: parent
                text: pin.fallback
                color: pin.win && pin.win.is_focused ? Theme.accentContainerText : Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Theme.captionStrongWeight
            }
        }

        Rectangle {
            visible: pin.win !== null
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            width: 3
            height: 3
            radius: 1.5
            color: pin.win && pin.win.is_focused ? Theme.accent : Theme.textSecondary
            opacity: pin.win && pin.win.is_focused ? 1.0 : 0.7

            Behavior on color { ColorAnimation { duration: Theme.effectiveDurBase } }
            Behavior on opacity { NumberAnimation { duration: Theme.effectiveDurFast } }
        }

        MouseArea {
            id: pinMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: pin.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

            onPressed: function(mouse) {
                if (mouse.button === Qt.LeftButton && bar.pinsViewItem) {
                    var p = mapToItem(bar.pinsViewItem.contentItem, mouse.x, mouse.y);
                    bar.beginPress("pin", pin.appId, p.x, p.y);
                }
            }
            onPositionChanged: function(mouse) {
                if (!pressed || !bar.pinsViewItem)
                    return;
                var p = mapToItem(bar.pinsViewItem.contentItem, mouse.x, mouse.y);
                bar.updatePress("pin", pin.appId, p.x, p.y);
            }
            onReleased: function(mouse) {
                if (mouse.button !== Qt.LeftButton)
                    return;
                var moved = bar.endPress("pin", pin.appId);
                if (!moved)
                    bar.activatePin(pin.appId);
            }
            onClicked: function(mouse) {
                if (mouse.button === Qt.MiddleButton) {
                    bar.launchApp(pin.appId);
                } else if (mouse.button === Qt.RightButton) {
                    var p = mapToItem(barContent, mouse.x, mouse.y);
                    bar.openPinMenu(pin.appId, p.x);
                }
            }
        }
    }

    component PinStrip: ListView {
        id: pinsView

        orientation: ListView.Horizontal
        interactive: false
        clip: false
        spacing: 2
        height: 30
        implicitWidth: contentWidth
        implicitHeight: 30
        Layout.alignment: Qt.AlignVCenter
        boundsBehavior: Flickable.StopAtBounds
        model: pinsModel
        delegate: PinItem {}

        Component.onCompleted: bar.pinsViewItem = pinsView

        displaced: Transition {
            NumberAnimation {
                properties: "x,y"
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
    }

    QsMenuOpener {
        id: trayMenuOpener
        menu: bar.trayMenu
    }

    Component {
        id: traySubmenuComponent
        QsMenuOpener {}
    }

    component TrayButton: Item {
        id: trayCell

        property var trayItem: null
        property string resolvedIcon: ""

        readonly property string rawIcon: trayItem && trayItem.icon ? String(trayItem.icon) : ""
        readonly property string label: {
            if (!trayItem)
                return "";
            var t = String(trayItem.tooltipTitle || "").trim();
            if (t.length > 0)
                return t;
            t = String(trayItem.title || "").trim();
            return t.length > 0 ? t : String(trayItem.id || "");
        }

        onRawIconChanged: resolvedIcon = ""

        width: 28
        height: 30
        scale: trayMouse.pressed ? 0.9 : (trayMouse.containsMouse ? 1.06 : 1.0)
        Accessible.name: label

        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 1
            anchors.bottomMargin: 1
            radius: Theme.radiusSm
            color: trayMouse.containsMouse ? Theme.hoverBg : "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Theme.effectiveDurFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveStandard
                }
            }
        }

        Image {
            id: trayImg
            anchors.centerIn: parent
            width: 19
            height: 19
            source: trayCell.resolvedIcon.length > 0 ? trayCell.resolvedIcon : trayCell.rawIcon
            sourceSize.width: 72
            sourceSize.height: 72
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: status === Image.Ready
            onStatusChanged: {
                if (status === Image.Error && trayCell.resolvedIcon.length === 0 && trayCell.trayItem) {
                    var iconName = String(trayCell.trayItem.icon || "");
                    if (iconName.length > 0) {
                        try {
                            var p = Quickshell.iconPath(iconName, true);
                            if (p && p.length > 0)
                                trayCell.resolvedIcon = p;
                        } catch (e) {}
                    }
                }
            }
        }

        BitIcon {
            anchors.centerIn: parent
            visible: !trayImg.visible
            name: "window"
            size: 16
            color: bar.barIconIdle
        }

        MouseArea {
            id: trayMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function(mouse) {
                var p = mapToItem(barContent, 0, 0);
                bar.activateTrayItem(trayCell.trayItem, mouse.button, p.x + trayCell.width, p.y + trayCell.height);
            }
            onWheel: function(wheel) {
                if (!trayCell.trayItem)
                    return;
                try {
                    trayCell.trayItem.scroll(wheel.angleDelta.y, false);
                } catch (e) {}
            }
        }
    }

    component TrayStrip: Row {
        Layout.alignment: Qt.AlignVCenter
        visible: bar.trayCount > 0
        spacing: 2

        Repeater {
            model: bar.trayItems
            delegate: TrayButton {
                trayItem: modelData
            }
        }
    }

    component StatusIcon: Item {
        id: si

        property string icon: ""
        property string iconVariant: "regular"
        property color iconColor: Theme.textPrimary
        property string accessibleName: ""

        signal clicked()
        signal wheeled(real deltaY)

        width: 28
        height: 30
        scale: siMouse.pressed ? 0.92 : 1.0
        Accessible.name: accessibleName

        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }

        BitIcon {
            anchors.centerIn: parent
            name: si.icon
            variant: si.iconVariant
            size: 17
            color: si.iconColor
        }

        MouseArea {
            id: siMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: si.clicked()
            onWheel: function(wheel) {
                si.wheeled(wheel.angleDelta.y);
                wheel.accepted = true;
            }
        }
    }

    component StatusCluster: Rectangle {
        id: cluster

        Layout.alignment: Qt.AlignVCenter
        implicitWidth: clusterRow.implicitWidth + 4
        implicitHeight: 30
        radius: Theme.radiusSm
        color: cluster.hovered
            ? Theme.withAlpha(Theme.textPrimary, Theme.dark ? 0.10 : 0.08)
            : Theme.withAlpha(Theme.textSecondary, 0.05)
        border.width: 1
        border.color: cluster.hovered
            ? Theme.withAlpha(Theme.outline, 0.75)
            : Theme.withAlpha(Theme.outline, 0.35)
        property bool hovered: false

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
        Behavior on border.color {
            ColorAnimation { duration: Theme.effectiveDurFast }
        }

        HoverHandler {
            id: clusterHover
            onHoveredChanged: cluster.hovered = hovered
        }

        // Clicar em qualquer ponto do grupo (inclusive vãos) abre o Control Center.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: bar.controlCenterRequested()
        }

        readonly property string networkIcon: {
            if (SystemStatus.netSummary.connected)
                return SystemStatus.netSummary.type === "wifi"
                    ? SystemStatus.connectedWifiIcon
                    : "cable";
            if (SystemStatus.wifiAvailable)
                return "wifi-off";
            return "cable";
        }
        readonly property color networkColor: SystemStatus.netSummary.connected ? bar.barIconActive : bar.barIconIdle

        readonly property string volumeIcon: {
            if (!SystemStatus.hasAudio || SystemStatus.audioMuted)
                return "speaker-mute";
            if (SystemStatus.volumePercent < 34)
                return "speaker-0";
            if (SystemStatus.volumePercent < 67)
                return "speaker-1";
            return "speaker";
        }
        readonly property color volumeColor: !SystemStatus.hasAudio
            ? bar.barIconIdle
            : (SystemStatus.audioMuted ? Theme.gold : bar.barIconIdle)

        readonly property color batteryColor: SystemStatus.batteryCharging
            ? Theme.success
            : (SystemStatus.batteryLevel === 2
                ? Theme.error
                : (SystemStatus.batteryLevel === 1 ? Theme.gold : bar.barIconIdle))

        Row {
            id: clusterRow
            anchors.centerIn: parent
            spacing: 0

            StatusIcon {
                icon: cluster.networkIcon
                iconColor: cluster.networkColor
                accessibleName: SystemStatus.netSummary.connected
                    ? I18n.tr("controlCenter.network") + ": " + SystemStatus.netSummary.name
                    : I18n.tr("controlCenter.network")
                onClicked: bar.controlCenterRequested()
            }

            StatusIcon {
                visible: SystemStatus.btAvailable
                icon: SystemStatus.btEnabled ? "bluetooth" : "bluetooth-off"
                iconColor: SystemStatus.btEnabled ? bar.barIconActive : bar.barIconIdle
                accessibleName: I18n.tr("controlCenter.bluetooth")
                onClicked: bar.controlCenterRequested()
            }

            StatusIcon {
                icon: cluster.volumeIcon
                iconColor: cluster.volumeColor
                accessibleName: I18n.tr("controlCenter.audio") + " " + String(SystemStatus.volumePercent) + "%"
                onClicked: bar.controlCenterRequested()
                onWheeled: function(deltaY) {
                    SystemStatus.adjustVolume(deltaY > 0 ? 0.05 : -0.05);
                }
            }

            // Bateria: ícone + percentual sempre juntos; clique abre o control center
            Item {
                id: batteryCell
                visible: SystemStatus.batteryVisible
                width: batteryRow.implicitWidth + 14
                height: 30
                Accessible.name: I18n.tr("controlCenter.battery") + " " + String(SystemStatus.batteryPercent) + "%"

                Row {
                    id: batteryRow
                    anchors.centerIn: parent
                    spacing: 4

                    BitIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: SystemStatus.batteryCharging ? "battery-charge" : "battery"
                        size: 17
                        color: cluster.batteryColor
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(SystemStatus.batteryPercent) + "%"
                        color: cluster.batteryColor
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Theme.captionStrongWeight
                    }
                }

                SequentialAnimation {
                    id: batteryPulse
                    loops: Animation.Infinite
                    running: SystemStatus.batteryVisible && SystemStatus.batteryLevel === 2
                        && !SystemStatus.batteryCharging && !Theme.reduceMotion
                    onRunningChanged: {
                        if (!running)
                            batteryRow.opacity = 1.0;
                    }
                    NumberAnimation {
                        target: batteryRow
                        property: "opacity"
                        to: 0.4
                        duration: 650
                        easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        target: batteryRow
                        property: "opacity"
                        to: 1.0
                        duration: 650
                        easing.type: Easing.InOutSine
                    }
                }

                MouseArea {
                    id: batteryMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.controlCenterRequested()
                }
            }

            // Manter acordado ativo: indicador na pílula de status (abre o Control Center).
            StatusIcon {
                visible: SystemStatus.keepAwake
                icon: "eye"
                iconVariant: "filled"
                iconColor: bar.barIconActive
                accessibleName: I18n.tr("controlCenter.keepAwake")
                    + (SystemStatus.keepAwakeMinutes > 0 ? " · " + SystemStatus.keepAwakeMinutes + " min" : "")
                onClicked: bar.controlCenterRequested()
            }
        }
    }

    // Região das notificações: sino + badge + DND.
    component NotificationBell: Item {
        id: bellRegion

        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 30
        implicitHeight: 30

        IconButton {
            anchors.fill: parent
            icon: Config.dnd ? "bell-off" : "bell"
            iconVariant: (!Config.dnd && Notifier.count > 0) ? "filled" : "regular"
            iconSize: 18
            buttonSize: 30
            iconColor: Config.dnd ? Theme.gold : bar.barIconIdle
            hoverIconColor: Config.dnd ? Theme.gold : bar.barIconActive
            accessibleName: I18n.tr("notifications.title")
            onClicked: bar.notificationsRequested()
        }

        Rectangle {
            visible: Notifier.count > 0
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 1
            anchors.topMargin: 1
            width: Math.max(14, notifBadgeText.implicitWidth + 7)
            height: 14
            radius: 7
            color: Theme.error
            border.width: 1
            border.color: Theme.bgBase

            Text {
                id: notifBadgeText
                anchors.centerIn: parent
                text: Notifier.count > 9 ? "9+" : String(Notifier.count)
                color: Theme.onError
                font.family: Theme.fontFamily
                font.pixelSize: 8
                font.weight: Theme.weightBold
            }
        }
    }

    component ClockPill: Rectangle {
        id: clock

        Layout.alignment: Qt.AlignVCenter
        implicitWidth: clockRow.implicitWidth + 18
        implicitHeight: 30
        radius: Theme.radiusSm
        color: clockMouse.containsMouse ? Theme.hoverBg : "transparent"

        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }

        Row {
            id: clockRow
            anchors.centerIn: parent
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDateTime(bar.now, "HH:mm")
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.compactStrongSize
                font.weight: Theme.compactStrongWeight
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 12
                color: Theme.separator
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: bar.dateText
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.captionSize
                font.weight: Theme.captionWeight
            }
        }

        MouseArea {
            id: clockMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
        }
    }

    component TabItem: Rectangle {
        id: tab

        required property string key
        required property string appId
        required property string title
        required property int count
        required property bool focused
        required property bool floating
        required property string mode
        required property var activeWindowId
        required property string cycleIcon
        required property string cycleLabel
        required property bool fullscreen
        required property bool edgeMax
        required property bool columnMax
        required property bool wide

        readonly property string iconSrc: bar.tabIconSource(tab.appId)
        readonly property real pixelRatio: {
            var s = bar.screen ? Number(bar.screen.devicePixelRatio) : 1.0;
            return (isFinite(s) && s > 0) ? s : 1.0;
        }
        readonly property string displayTitle: {
            var t = String(tab.title || "");
            if (t.length > 0)
                return t;
            return bar.appDisplayName(tab.appId);
        }
        readonly property string fallback: {
            var n = bar.appDisplayName(tab.appId);
            return n.length > 0 ? n.charAt(0).toUpperCase() : "?";
        }
        readonly property real titleWidth: {
            var w = titleMetrics.advanceWidth(displayTitle);
            return Math.min(Theme.tabTitleMaxWidth, Math.max(12, w + 2));
        }
        readonly property real actionsWidth: Theme.tabActionPx * 2 + Theme.tabActionGap
        readonly property bool showActions: tab.focused
        readonly property bool dragging: bar.dragActive && bar.dragKind === "tab" && bar.dragKey === tab.key
        readonly property int notifyCount: Notifier.countForApp(tab.appId)
        // Estado de carregamento da janela do Bit Cubo Web correspondente
        // (vem do CEF pelo `bitcubo-web watch`).
        readonly property var webInfo: bar.webWindowFor(tab.appId)
        readonly property bool webLoading: !!(tab.webInfo && tab.webInfo.loading === true)
        readonly property real webProgress: {
            var p = tab.webInfo ? Number(tab.webInfo.progress) : 0;
            return isFinite(p) ? Math.max(0, Math.min(1, p)) : 0;
        }
        property real loadFill: 0
        property bool loadActive: false

        Timer {
            id: loadHideTimer
            interval: 280
            repeat: false
            onTriggered: tab.loadActive = false
        }

        onWebLoadingChanged: {
            if (tab.webLoading) {
                loadHideTimer.stop();
                tab.loadActive = true;
                tab.loadFill = Math.max(0.06, tab.webProgress);
            } else if (tab.loadActive) {
                tab.loadFill = 1.0;
                loadHideTimer.restart();
            }
        }
        onWebProgressChanged: {
            if (tab.webLoading)
                tab.loadFill = Math.max(0.06, tab.webProgress);
        }
        Component.onCompleted: {
            if (tab.webLoading) {
                tab.loadActive = true;
                tab.loadFill = Math.max(0.06, tab.webProgress);
            }
        }
        Behavior on loadFill {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }

        FontMetrics {
            id: titleMetrics
            font.family: Theme.fontFamily
            font.pixelSize: Theme.compactStrongSize
            font.weight: tab.focused ? Theme.compactStrongWeight : Theme.compactWeight
        }

        width: Math.max(tab.focused ? 104 : 58, Math.min(Theme.tabMaxWidth,
            8 + Theme.tabIconPx + 6 + titleWidth + 8
            + (tab.focused ? 6 + actionsWidth + 4 : 0)))
        height: Theme.tabHeight
        radius: Theme.tabRadius
        color: tab.focused
            ? Theme.tabActiveBg
            : (tabMouse.containsMouse || tab.dragging ? Theme.hoverBg : "transparent")
        border.width: 1
        border.color: tab.focused ? Theme.tabActiveBorder : "transparent"
        opacity: tab.dragging ? 0.82 : (tab.focused ? 1.0 : 0.94)
        z: tab.dragging ? 3 : 0
        scale: tab.dragging ? 1.03 : (tabMouse.pressed ? 0.985 : (tabMouse.containsMouse && !tab.focused ? 1.012 : 1.0))

        Behavior on width {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
        Behavior on color {
            ColorAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }
        Behavior on border.color {
            ColorAnimation { duration: Theme.effectiveDurBase }
        }
        Behavior on opacity {
            NumberAnimation { duration: Theme.effectiveDurBase }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }

        Item {
            id: iconBox
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.tabIconPx
            height: Theme.tabIconPx

            Image {
                id: tabIconImg
                anchors.fill: parent
                source: tab.iconSrc
                sourceSize.width: Math.ceil(Theme.tabIconPx * tab.pixelRatio)
                sourceSize.height: Math.ceil(Theme.tabIconPx * tab.pixelRatio)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                visible: tab.iconSrc.length > 0 && status === Image.Ready
            }

            Rectangle {
                anchors.fill: parent
                visible: !tabIconImg.visible
                radius: 5
                color: tab.focused ? Theme.accentContainer : Theme.bgHighest

                Behavior on color { ColorAnimation { duration: Theme.effectiveDurBase } }

                Text {
                    anchors.centerIn: parent
                    text: tab.fallback
                    color: tab.focused ? Theme.accentContainerText : Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Theme.captionStrongWeight
                }
            }

            Rectangle {
                id: countBadge
                visible: tab.count > 1
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: -4
                anchors.bottomMargin: -4
                width: 13
                height: 13
                radius: 6.5
                color: Theme.accent
                border.width: 1
                border.color: Theme.bgBase
                z: 2
                scale: visible ? 1.0 : 0.5
                opacity: visible ? 1.0 : 0.0

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.effectiveDurBase
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curveStandard
                    }
                }
                Behavior on opacity { NumberAnimation { duration: Theme.effectiveDurFast } }

                Text {
                    anchors.centerIn: parent
                    text: tab.count > 9 ? "9+" : String(tab.count)
                    color: Theme.accentOn
                    font.family: Theme.fontFamily
                    font.pixelSize: 7
                    font.weight: Theme.weightBold
                }
            }

            Rectangle {
                id: notifyBadge
                visible: tab.notifyCount > 0
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: -5
                anchors.topMargin: -5
                width: Math.max(13, notifyBadgeText.implicitWidth + 6)
                height: 13
                radius: 6.5
                color: Theme.error
                border.width: 1
                border.color: Theme.bgBase
                z: 3

                Text {
                    id: notifyBadgeText
                    anchors.centerIn: parent
                    text: tab.notifyCount > 9 ? "9+" : String(tab.notifyCount)
                    color: Theme.onError
                    font.family: Theme.fontFamily
                    font.pixelSize: 7
                    font.weight: Theme.weightBold
                }
            }
        }

        Text {
            id: titleText
            anchors.left: iconBox.right
            anchors.leftMargin: 6
            anchors.right: tab.focused ? tabActions.left : parent.right
            anchors.rightMargin: tab.focused ? 6 : 8
            anchors.verticalCenter: parent.verticalCenter
            text: tab.displayTitle
            color: tab.focused ? Theme.accentContainerText : Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.compactStrongSize
            font.weight: tab.focused ? Theme.compactStrongWeight : Theme.compactWeight
            elide: Text.ElideRight
            maximumLineCount: 1
            wrapMode: Text.NoWrap

            Behavior on color {
                ColorAnimation { duration: Theme.effectiveDurBase }
            }
        }

        Row {
            id: tabActions
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.tabActionGap
            z: 2
            opacity: tab.showActions ? 1.0 : 0.0
            enabled: tab.showActions
            scale: tab.showActions ? 1.0 : 0.86

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.effectiveDurFast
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

            IconButton {
                icon: tab.cycleIcon
                iconSize: 13
                buttonSize: Theme.tabActionPx
                showBackground: true
                iconColor: tab.focused ? Theme.accentContainerText : Theme.textSecondary
                hoverIconColor: tab.focused ? Theme.accentContainerText : Theme.textPrimary
                accessibleName: tab.cycleLabel
                onClicked: bar.cycleTabKey(tab.key)
            }

            IconButton {
                icon: "close"
                iconSize: 12
                buttonSize: Theme.tabActionPx
                showBackground: true
                destructive: true
                iconColor: tab.focused ? Theme.accentContainerText : Theme.textSecondary
                hoverIconColor: Theme.error
                accessibleName: I18n.tr("bar.close")
                onClicked: bar.niri.closeWindow(tab.activeWindowId)
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            width: tab.focused ? Math.min(26, Math.max(14, tab.width * 0.2)) : 14
            height: 2
            radius: 1
            color: Theme.accent
            opacity: tab.focused && !tab.loadActive ? 0.9 : 0.0
            z: 2

            Behavior on width {
                NumberAnimation {
                    duration: Theme.effectiveDurBase
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveStandard
                }
            }
            Behavior on opacity { NumberAnimation { duration: Theme.effectiveDurBase } }
        }

        // Barra de carregamento (abas do Bit Cubo Web): trilha fina na base
        // da aba com preenchimento acompanhando o progresso real do CEF;
        // completa e some suavemente quando a página termina.
        Rectangle {
            id: loadTrack
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 7
            anchors.rightMargin: 7
            anchors.bottomMargin: 2
            height: 2
            radius: 1
            color: Theme.withAlpha(Theme.accent, 0.22)
            opacity: tab.loadActive ? 1.0 : 0.0
            visible: opacity > 0.001
            z: 3

            Behavior on opacity {
                NumberAnimation {
                    duration: tab.loadActive ? Theme.effectiveDurFast : Theme.effectiveDurBase
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: tab.loadActive ? Theme.curveDecelerate : Theme.curveAccelerate
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(2, parent.width * Math.min(1, tab.loadFill))
                radius: 1
                color: Theme.accent
            }
        }

        MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: tab.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

            onPressed: function(mouse) {
                if (mouse.button === Qt.LeftButton) {
                    var p = mapToItem(tabsView.contentItem, mouse.x, mouse.y);
                    bar.beginPress("tab", tab.key, p.x, p.y);
                }
            }
            onPositionChanged: function(mouse) {
                if (!pressed)
                    return;
                var p = mapToItem(tabsView.contentItem, mouse.x, mouse.y);
                bar.updatePress("tab", tab.key, p.x, p.y);
            }
            onReleased: function(mouse) {
                if (mouse.button !== Qt.LeftButton)
                    return;
                var moved = bar.endPress("tab", tab.key);
                if (!moved)
                    bar.niri.focusWindow(tab.activeWindowId);
            }
            onClicked: function(mouse) {
                if (mouse.button === Qt.MiddleButton) {
                    bar.niri.closeWindow(tab.activeWindowId);
                } else if (mouse.button === Qt.RightButton) {
                    var p = mapToItem(barContent, mouse.x, mouse.y);
                    bar.openTabMenu(tab.key, p.x);
                }
            }
        }
    }

    // ── Fundo de vidro full-width ───────────────────────────────────────

    Rectangle {
        anchors.fill: parent
        color: Theme.barTint
        opacity: bar.revealed ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurMedium
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.glassHighlight }
                GradientStop { position: 0.5; color: "transparent" }
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.glassBorder
        }
    }

    // ── Conteúdo ────────────────────────────────────────────────────────

    RowLayout {
        id: barContent
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 6
        opacity: bar.revealed ? 1.0 : 0.0
        transform: Translate { y: bar.revealOffset }

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurSlow
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        IconButton {
            icon: "apps"
            iconSize: 18
            buttonSize: 30
            iconColor: bar.barIconIdle
            hoverIconColor: bar.barIconActive
            accessibleName: I18n.tr("bar.launcher")
            onClicked: bar.openLauncher()
        }

        WorkspaceDots {}

        BarSeparator { visible: bar.showDots }

        PinStrip {}

        BarSeparator { visible: pinsModel.count > 0 }

        // Faixa de abas + botão +
        Item {
            id: tabsArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                ListView {
                    id: tabsView
                    width: Math.min(contentWidth, Math.max(0, tabsArea.width - addButton.width - 4))
                    height: Theme.tabHeight
                    anchors.verticalCenter: parent.verticalCenter
                    orientation: ListView.Horizontal
                    interactive: false
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    model: tabsModel

                    delegate: TabItem {}

                    add: Transition {
                        NumberAnimation {
                            property: "opacity"
                            from: 0.0
                            to: 1.0
                            duration: Theme.effectiveDurBase
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.curveDecelerate
                        }
                    }
                    remove: Transition {
                        NumberAnimation {
                            property: "opacity"
                            to: 0.0
                            duration: Theme.effectiveDurFast
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.curveAccelerate
                        }
                    }
                    displaced: Transition {
                        NumberAnimation {
                            properties: "x,y"
                            duration: Theme.effectiveDurBase
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.curveStandard
                        }
                    }

                    onCountChanged: Qt.callLater(bar.revealFocusedTab)

                    KineticScroll {
                        flickable: tabsView
                        scrollHorizontal: true
                        scrollVertical: false
                        onScrollStarted: tabScrollAnim.stop()
                    }
                }

                IconButton {
                    id: addButton
                    icon: "add"
                    iconSize: 17
                    buttonSize: 30
                    iconColor: bar.barIconIdle
                    hoverIconColor: bar.barIconActive
                    accessibleName: I18n.tr("bar.newTab")
                    onClicked: bar.openNewTab()
                }
            }
        }

        BarSeparator { visible: bar.trayCount > 0 }

        // Região direita: cada área (tray, cluster do Control Center, sino e
        // relógio) tem largura implícita própria; o RowLayout reflui o conjunto
        // e a faixa de abas cede espaço sem sobreposição quando algum ícone
        // aparece/desaparece (ex.: indicador de Manter acordado).
        RowLayout {
            id: rightRegions
            Layout.alignment: Qt.AlignVCenter
            spacing: 6

            TrayStrip {}

            StatusCluster {}

            NotificationBell {}

            ClockPill {}
        }
    }

    // ── Menu de contexto (PopupWindow) ──────────────────────────────────

    PopupWindow {
        id: ctxMenu

        visible: bar.menuVisible
        anchor.window: bar
        anchor.rect.x: Math.round(bar.menuX)
        anchor.rect.y: Theme.barHeight + 6
        color: "transparent"
        implicitWidth: bar.menuWidth
        implicitHeight: menuColumn.implicitHeight + 10
        grabFocus: true

        onVisibleChanged: {
            if (!visible && bar.menuVisible)
                bar.dismissMenu();
        }

        Item {
            id: menuRoot
            anchors.fill: parent
            focus: true
            opacity: bar.menuProgress
            transform: Scale {
                origin.x: 0
                origin.y: 0
                xScale: 0.96 + 0.04 * bar.menuProgress
                yScale: 0.96 + 0.04 * bar.menuProgress
            }

            Keys.onEscapePressed: bar.closeMenu()

            GlassSurface {
                id: menuSurface
                anchors.fill: parent
                glassRadius: Theme.radiusLg
                tint: Theme.glassPopup
            }

            Column {
                id: menuColumn
                x: 5
                y: 5
                width: parent.width - 10

                // Cabeçalho com app + título
                Item {
                    width: menuColumn.width
                    height: 32

                    Item {
                        id: menuHeaderIcon
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        readonly property string iconSrc: bar.menuTarget ? bar.appIconSource(bar.menuTarget.appId) : ""

                        Image {
                            id: menuHeaderImg
                            anchors.fill: parent
                            source: menuHeaderIcon.iconSrc
                            sourceSize.width: 36
                            sourceSize.height: 36
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            visible: menuHeaderIcon.iconSrc.length > 0 && status === Image.Ready
                        }

                        BitIcon {
                            anchors.centerIn: parent
                            visible: !menuHeaderImg.visible
                            name: "window"
                            size: 16
                            color: Theme.textSecondary
                        }
                    }

                    Text {
                        anchors.left: menuHeaderIcon.right
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: bar.menuTitle
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.compactStrongSize
                        font.weight: Theme.compactStrongWeight
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                    }
                }

                Rectangle {
                    width: menuColumn.width
                    height: 1
                    color: Theme.separator
                    opacity: 0.9
                }

                // Ações de aba
                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "tab"
                    enabled: bar.menuTarget ? !bar.menuTarget.floating : false
                    icon: "column"
                    label: I18n.tr("actions.expandColumn", Config.wideColumnPercent)
                    selected: bar.menuTarget ? (bar.menuTarget.floating !== true && bar.menuTarget.mode === "wide") : false
                    onClicked: {
                        var t = bar.menuTarget;
                        bar.closeMenu();
                        bar.niri.setColumnPercent(t, Config.wideColumnPercent);
                    }
                }

                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "tab"
                    enabled: bar.menuTarget ? !bar.menuTarget.floating : false
                    icon: "column"
                    label: I18n.tr("actions.normalWidth", Theme.defaultColumnPercent)
                    selected: bar.menuTarget ? (bar.menuTarget.floating !== true && bar.menuTarget.mode === "normal" && bar.menuTarget.wide !== true) : false
                    onClicked: {
                        var t = bar.menuTarget;
                        bar.closeMenu();
                        bar.niri.setColumnPercent(t, Theme.defaultColumnPercent);
                    }
                }

                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "tab"
                    icon: bar.menuIsMax ? "restore" : "expand"
                    label: bar.menuIsMax ? I18n.tr("actions.restore") : I18n.tr("actions.maximize")
                    onClicked: {
                        var t = bar.menuTarget;
                        bar.closeMenu();
                        bar.niri.toggleMaximizeColumn(t.activeWindowId, t, t.floating === true);
                    }
                }

                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "tab"
                    icon: "fullscreen"
                    label: bar.menuTarget && bar.menuTarget.fullscreen === true ? I18n.tr("actions.exitFullscreen") : I18n.tr("actions.fullscreen")
                    onClicked: {
                        var t = bar.menuTarget;
                        bar.closeMenu();
                        bar.niri.toggleFullscreen(t.activeWindowId);
                    }
                }

                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "tab"
                    icon: "window"
                    label: bar.menuTarget && bar.menuTarget.floating === true ? I18n.tr("actions.tileWindow") : I18n.tr("actions.floatWindow")
                    onClicked: {
                        var t = bar.menuTarget;
                        bar.closeMenu();
                        bar.niri.toggleFloating(t.activeWindowId);
                    }
                }

                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "tab"
                        && bar.menuTarget !== null
                        && bar.canInstallWebTab(bar.menuTarget.appId)
                    enabled: !bar.webInstallBusy
                    icon: "apps"
                    label: I18n.tr("actions.installWebApp")
                    onClicked: {
                        var t = bar.menuTarget;
                        bar.closeMenu();
                        if (t)
                            bar.installWebTab(t.appId);
                    }
                }

                Rectangle {
                    width: menuColumn.width
                    height: 1
                    color: Theme.separator
                    opacity: 0.9
                    visible: bar.menuKind === "tab" && bar.otherWorkspaces.length > 0
                }

                Repeater {
                    model: bar.menuKind === "tab" ? bar.otherWorkspaces : []

                    delegate: BitMenuItem {
                        width: menuColumn.width
                        label: I18n.tr("actions.moveToWorkspace", modelData.name && String(modelData.name).length > 0 ? String(modelData.name) : String(modelData.idx))
                        onClicked: {
                            var t = bar.menuTarget;
                            var ws = modelData;
                            bar.closeMenu();
                            bar.niri.moveWindowToWorkspace(t.activeWindowId, ws);
                        }
                    }
                }

                // Ações de pin
                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "pin" && bar.menuTarget !== null && bar.windowForApp(bar.menuTarget.appId) !== null
                    icon: "window"
                    label: I18n.tr("actions.focusWindow")
                    onClicked: {
                        var appId = bar.menuTarget.appId;
                        bar.closeMenu();
                        var w = bar.windowForApp(appId);
                        if (w && bar.niri)
                            bar.niri.focusWindow(w.id);
                    }
                }

                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "pin"
                    icon: "window-new"
                    label: I18n.tr("actions.openNewWindow")
                    onClicked: {
                        var appId = bar.menuTarget.appId;
                        bar.closeMenu();
                        bar.launchApp(appId);
                    }
                }

                Rectangle {
                    width: menuColumn.width
                    height: 1
                    color: Theme.separator
                    opacity: 0.9
                    visible: bar.menuKind === "tab"
                }

                BitMenuItem {
                    width: menuColumn.width
                    visible: bar.menuKind === "tab"
                    icon: "close"
                    label: I18n.tr("actions.closeTab")
                    destructive: true
                    onClicked: {
                        var t = bar.menuTarget;
                        bar.closeMenu();
                        bar.niri.closeWindow(t.activeWindowId);
                    }
                }
            }
        }
    }
    // ── Menu do tray SNI (PopupWindow em vidro) ─────────────────────────

    PopupWindow {
        id: trayPopup

        visible: bar.trayMenuVisible
        anchor.window: bar
        anchor.rect.x: Math.round(bar.trayMenuX)
        anchor.rect.y: Theme.barHeight + 6
        color: "transparent"
        implicitWidth: bar.trayMenuWidth
        implicitHeight: trayMenuColumn.implicitHeight + 10
        grabFocus: true

        onVisibleChanged: {
            if (!visible && bar.trayMenuVisible)
                bar.dismissTrayMenu();
        }

        Item {
            id: trayMenuRoot
            anchors.fill: parent
            focus: true
            opacity: bar.trayMenuProgress
            transform: Scale {
                origin.x: 0
                origin.y: 0
                xScale: 0.96 + 0.04 * bar.trayMenuProgress
                yScale: 0.96 + 0.04 * bar.trayMenuProgress
            }

            Keys.onEscapePressed: bar.closeTrayMenu()

            GlassSurface {
                anchors.fill: parent
                glassRadius: Theme.radiusLg
                tint: Theme.glassPopup
            }

            Column {
                id: trayMenuColumn
                x: 5
                y: 5
                width: parent.width - 10

                // Cabeçalho de submenu: voltar + título do nível pai
                RowLayout {
                    visible: bar.trayInSubmenu
                    width: trayMenuColumn.width
                    height: visible ? 30 : 0
                    spacing: 4

                    Rectangle {
                        width: 24
                        height: 24
                        radius: 6
                        color: backMouse.containsMouse ? Theme.hoverBg : "transparent"

                        BitIcon {
                            anchors.centerIn: parent
                            name: "chevron-down"
                            size: 14
                            color: Theme.textSecondary
                            rotation: 90
                        }

                        MouseArea {
                            id: backMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: bar.trayMenuBack()
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: bar.trayMenuTitle
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.compactStrongSize
                        font.weight: Theme.compactStrongWeight
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                Rectangle {
                    visible: bar.trayInSubmenu
                    width: trayMenuColumn.width
                    height: 1
                    color: Theme.separator
                    opacity: 0.9
                }

                Repeater {
                    model: bar.trayMenuEntries

                    delegate: Item {
                        width: trayMenuColumn.width
                        height: modelData.isSeparator ? 9 : 30

                        Rectangle {
                            visible: modelData.isSeparator === true
                            anchors.verticalCenter: parent.verticalCenter
                            x: 4
                            width: parent.width - 8
                            height: 1
                            color: Theme.separator
                            opacity: 0.9
                        }

                        BitMenuItem {
                            visible: modelData.isSeparator !== true
                            width: parent.width - (modelData.hasChildren === true ? 18 : 0)
                            height: 30
                            label: modelData.text || ""
                            enabled: modelData.enabled !== false
                            selected: modelData.checkState === Qt.Checked
                            iconSource: modelData.icon && String(modelData.icon).length > 0 ? String(modelData.icon) : ""
                            onClicked: bar.triggerTrayEntry(modelData)
                        }

                        BitIcon {
                            visible: modelData.isSeparator !== true && modelData.hasChildren === true
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            name: "chevron-down"
                            size: 14
                            color: Theme.textSecondary
                            rotation: -90
                        }
                    }
                }
            }
        }
    }

}
