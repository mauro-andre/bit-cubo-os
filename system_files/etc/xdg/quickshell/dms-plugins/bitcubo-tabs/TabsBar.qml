import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Common
import qs.Services
import qs.DCommon.Common as DCommonCommon
import qs.DCommon.Widgets
import qs.Widgets
import qs.Modules.Plugins

// bitcuboTabs — chrome superior do Bit Cubo OS:
// - workspace dots discretos (Niri/CompositorService);
// - pinned apps como atalhos fixos só de ícone;
// - abas = colunas do workspace atual do niri, com favicon, título e fechar;
// - botão + para abrir uma nova aba do Bit Cubo Web no fim da faixa;
// - drag para reordenar pins/colunas, preview compacto no hover e menu de contexto.
PluginComponent {
    id: root

    layerNamespacePlugin: "bitcubo-tabs"

    readonly property int iconPx: Math.max(16, Math.round(root.iconSizeLarge * 1.25))
    readonly property int pinCellW: root.iconPx + 10
    readonly property int cellH: Math.max(root.iconPx + 6, Math.min(root.widgetThickness, root.iconPx + 10))
    readonly property int tabIconPx: Math.max(16, Math.round(root.iconPx * 0.8))
    readonly property int tabHeight: Math.max(28, Math.min(root.widgetThickness + 2, 34))
    readonly property int tabMinWidth: 124
    readonly property int tabMaxWidth: 210
    readonly property int tabMaxTitleWidth: 142
    readonly property int tabCloseWidth: 20
    readonly property int plusButtonWidth: 32
    readonly property int maxVisibleWorkspaces: 5
    readonly property real tabMaxAreaWidth: {
        var screen = root.parentScreen;
        var width = Number((screen && screen.width) || 1440);
        return Math.max(240, width - 620);
    }

    property int desktopRevision: 0
    property var webWindows: ({})
    property int webRevision: 0

    // Faixa de abas: mantém delegates estáveis (ListModel) para animar hover,
    // foco, drag e inserção sem recriar todas as abas a cada evento do niri.
    property var tabItems: []
    property var tabItemsByKey: ({})
    property bool pendingNewTab: false
    property var pendingNewTabBeforeIds: ({})
    property int pendingMoveWindowId: -1

    ListModel {
        id: tabsModel
    }

    Timer {
        id: tabsSyncTimer
        interval: 0
        repeat: false
        onTriggered: root.syncTabsModel()
    }

    Timer {
        id: pendingNewTabTimer
        interval: 5000
        repeat: false
        onTriggered: {
            root.pendingNewTab = false;
            root.pendingMoveWindowId = -1;
        }
    }

    Timer {
        id: pendingMoveTimer
        interval: 140
        repeat: false
        onTriggered: root.finishPendingNewTabMove()
    }

    WorkspaceSwitcherModel {
        id: workspaceModel
        screenName: root.parentScreen ? (root.parentScreen.name || "") : ""
        followFocus: false
        moveToOutput: false
        occupiedOnly: false
        showAllTags: false
        showPadding: false
        showSpecial: false
        showEmpty: false
        reverseScrolling: false
    }

    readonly property var workspaceEntriesRaw: workspaceModel.realWorkspaces || []
    readonly property bool showWorkspaceDots: workspaceEntriesRaw.length > 1
    readonly property var workspaceEntries: {
        var list = workspaceEntriesRaw;
        if (list.length <= root.maxVisibleWorkspaces)
            return list;
        var activeIndex = 0;
        for (var i = 0; i < list.length; i++) {
            if (workspaceModel.isActive(list[i])) {
                activeIndex = i;
                break;
            }
        }
        var start = Math.max(0, Math.min(list.length - root.maxVisibleWorkspaces, activeIndex - Math.floor(root.maxVisibleWorkspaces / 2)));
        return list.slice(start, start + root.maxVisibleWorkspaces);
    }

    // Hover preview: compact card with app identity and quick actions. Live
    // toplevel capture is unavailable on niri 26.04 in Quickshell.
    property Item hoveredCell: null
    property Item previewCell: null
    property Item previewSuppressedCell: null
    property var previewInfo: null
    property point previewAnchorPoint: Qt.point(0, 0)
    property bool previewActive: false
    property bool previewRendered: false
    property bool previewReveal: false
    property bool previewCardHovered: false

    readonly property real previewCardWidth: 336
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
            isPt = locale.indexOf("pt") === 0 || locale.indexOf("pt_") === 0 || locale.indexOf("pt-") === 0;
        }
        var value = isPt ? I18n.trFor("bitcuboTabs", term) : term;
        for (var j = 0; j < args.length; j++)
            value = value.arg(args[j]);
        return value;
    }

    // Drag state (pins reordenam barPinnedApps; colunas usam move-column-to-index no niri).
    property bool dragging: false
    property string dragKind: ""
    property int dragIndex: -1
    property int dropSlot: -1
    property string pressKind: ""
    property int pressIndex: -1
    property real pressX: 0
    property real dropMarkerX: 0
    property Item barRowItem: null
    property var pinsRep: null
    property var runsRep: null
    property Item tabFlickableRef: null
    property var tabScrollAnimation: null

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.desktopRevision++;
        }
    }

    Component.onCompleted: root.scheduleTabsSync()

    Process {
        id: webWindowsProcess
        command: [root.webCli, "windows", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                var map = ({});
                var raw = String(text || "").trim();
                if (raw.length > 0) {
                    try {
                        var list = JSON.parse(raw);
                        if (Array.isArray(list)) {
                            for (var i = 0; i < list.length; i++) {
                                var win = list[i];
                                if (win && win.app_id)
                                    map[String(win.app_id)] = win;
                            }
                        }
                    } catch (e) {
                        console.warn("bitcuboTabs: falha ao ler bitcubo-web windows:", e);
                    }
                }
                root.webWindows = map;
                root.webRevision++;
            }
        }
    }

    Timer {
        interval: 1500
        running: true
        repeat: true
        onTriggered: {
            if (!webWindowsProcess.running)
                webWindowsProcess.running = true;
        }
    }

    Connections {
        target: NiriService
        function onWindowsChanged() {
            if (root.previewInfo && root.previewInfo.kind === "window" && !root.previewWindowRef)
                root.closePreview();
            root.scheduleTabsSync();
            root.checkPendingNewTab();
        }
        function onAllWorkspacesChanged() { root.scheduleTabsSync(); }
        function onWorkspacesChanged() { root.scheduleTabsSync(); }
        function onFocusedWorkspaceIdChanged() { root.scheduleTabsSync(); }
        function onCurrentOutputChanged() { root.scheduleTabsSync(); }
        function onOutputsChanged() { root.scheduleTabsSync(); }
    }

    Connections {
        target: root
        function onWebRevisionChanged() { root.scheduleTabsSync(); }
        function onDesktopRevisionChanged() { root.scheduleTabsSync(); }
    }

    Timer {
        id: previewShowTimer
        interval: Math.max(120, Math.round(Theme.tooltipDelay * 0.8))
        repeat: false
        onTriggered: {
            if (!root.hoveredCell || root.dragging)
                return;
            if (root.previewSuppressedCell === root.hoveredCell)
                return;
            root.showPreviewNow(root.hoveredCell);
        }
    }

    Timer {
        id: previewHideTimer
        interval: 280
        repeat: false
        onTriggered: {
            if (root.hoveredCell || root.previewCardHovered)
                return;
            root.closePreview();
        }
    }

    Timer {
        id: previewRevealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (root.previewActive)
                root.previewReveal = true;
        }
    }

    Timer {
        id: previewCloseTimer
        interval: (Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects) + 20
        repeat: false
        onTriggered: {
            if (root.previewActive)
                return;
            root.previewRendered = false;
            root.previewInfo = null;
            root.previewCell = null;
            root.previewCardHovered = false;
        }
    }

    readonly property var pinModel: {
        var pins = SessionData.barPinnedApps;
        var out = [];
        if (Array.isArray(pins)) {
            for (var i = 0; i < pins.length; i++) {
                if (typeof pins[i] === "string" && pins[i].length > 0) {
                    out.push({
                        "key": "pin_" + pins[i],
                        "kind": "pin",
                        "appId": pins[i],
                        "title": "",
                        "count": 0,
                        "focused": false,
                        "floating": false,
                        "index": i
                    });
                }
            }
        }
        return out;
    }

    function scheduleTabsSync() {
        if (tabsSyncTimer.running)
            return;
        tabsSyncTimer.restart();
    }

    function syncTabsModel() {
        var result = root.buildNiriModel();
        var items = result.items;
        var map = ({});
        var wanted = ({});
        for (var i = 0; i < items.length; i++) {
            map[items[i].key] = items[i];
            wanted[items[i].key] = true;
        }
        for (var r = tabsModel.count - 1; r >= 0; r--) {
            if (!wanted[tabsModel.get(r).tabKey])
                tabsModel.remove(r, 1);
        }
        for (var idx = 0; idx < items.length; idx++) {
            var key = items[idx].key;
            var cur = -1;
            for (var j = idx; j < tabsModel.count; j++) {
                if (tabsModel.get(j).tabKey === key) {
                    cur = j;
                    break;
                }
            }
            if (cur === -1)
                tabsModel.insert(idx, { "tabKey": key });
            else if (cur !== idx)
                tabsModel.move(cur, idx, 1);
        }
        while (tabsModel.count > items.length)
            tabsModel.remove(tabsModel.count - 1, 1);
        root.tabItems = items;
        root.tabItemsByKey = map;
        Qt.callLater(root.revealActiveTab);
    }

    function buildNiriModel() {
        var result = {
            "items": [],
            "tiledCount": 0
        };
        if (!NiriService || !NiriService.windows)
            return result;

        var wsId = String(NiriService.focusedWorkspaceId || "");
        var wins = NiriService.windows || [];
        var activeWindowId = null;
        var allWs = NiriService.allWorkspaces || [];
        for (var wi = 0; wi < allWs.length; wi++) {
            if (String(allWs[wi].id) === wsId) {
                activeWindowId = allWs[wi].active_window_id;
                break;
            }
        }

        var colsByKey = ({});
        var colOrder = [];

        for (var i = 0; i < wins.length; i++) {
            var w = wins[i];
            if (String(w.workspace_id) !== wsId)
                continue;
            // Diálogos/OAuth/popups flutuantes ficam fora da faixa de abas.
            if (w.is_floating)
                continue;
            var pos = w.layout && w.layout.pos_in_scrolling_layout;
            var col = (pos && pos.length >= 2) ? pos[0] : 1000000000;
            var row = (pos && pos.length >= 2) ? pos[1] : 0;
            var key = "col_" + col;
            if (!colsByKey[key]) {
                colsByKey[key] = {
                    "col": col,
                    "entries": []
                };
                colOrder.push(key);
            }
            colsByKey[key].entries.push({
                "win": w,
                "row": row
            });
        }

        colOrder.sort(function(a, b) {
            return (colsByKey[a].col - colsByKey[b].col) || (a < b ? -1 : 1);
        });

        var items = [];
        for (var ci = 0; ci < colOrder.length; ci++) {
            var group = colsByKey[colOrder[ci]];
            group.entries.sort(function(a, b) {
                return (a.row - b.row) || (a.win.id - b.win.id);
            });
            var colWins = [];
            for (var e = 0; e < group.entries.length; e++)
                colWins.push(group.entries[e].win);

            var active = null;
            for (var a = 0; a < colWins.length; a++) {
                if (colWins[a].id === activeWindowId) {
                    active = colWins[a];
                    break;
                }
            }
            if (!active) {
                for (var b = 0; b < colWins.length; b++) {
                    if (colWins[b].is_focused) {
                        active = colWins[b];
                        break;
                    }
                }
            }
            if (!active)
                active = colWins[0];

            var focused = false;
            for (var f = 0; f < colWins.length; f++) {
                if (colWins[f].is_focused) {
                    focused = true;
                    break;
                }
            }

            items.push({
                "key": "ws" + wsId + "_w" + String(colWins[0].id),
                "kind": "column",
                "appId": active.app_id || "",
                "title": active.title || "",
                "windows": colWins,
                "activeWindowId": active.id,
                "count": colWins.length,
                "focused": focused,
                "floating": false,
                "draggable": true,
                "index": items.length
            });
        }

        result.items = items;
        result.tiledCount = items.length;
        return result;
    }

    function itemForCell(cell) {
        if (!cell || !cell.cellData)
            return null;
        return cell.cellData;
    }

    function indexOfTabKey(key) {
        for (var i = 0; i < root.tabItems.length; i++) {
            if (root.tabItems[i].key === key)
                return i;
        }
        return -1;
    }

    function isWebBrowserAppId(appId) {
        var id = String(appId || "");
        return id === "bitcubo-web-browser" || id.indexOf("bitcubo-web-browser-") === 0
            || id.indexOf("bitcubo-web-browser-popup") === 0;
    }

    function isWebSiteAppId(appId) {
        return String(appId || "").indexOf("bitcubo-web-app-site-") === 0;
    }

    function isWebWindowAppId(appId) {
        return root.isWebBrowserAppId(appId) || root.isWebSiteAppId(appId);
    }

    function isInstallableWebAppId(appId) {
        return root.isWebBrowserAppId(appId) || root.isWebSiteAppId(appId);
    }

    function primaryNameFor(appId, title) {
        var id = String(appId || "");
        var webWin = root.webWindows[id];
        if (root.isWebWindowAppId(id) || webWin) {
            var t = String(title || (webWin && webWin.title) || "").trim();
            if (t.length > 0)
                return t;
            var fallbackWeb = root.appDisplayName(id, "");
            return fallbackWeb && fallbackWeb !== "?" ? fallbackWeb : (id || "?");
        }
        var name = root.appDisplayName(id, title || "");
        if (!name || name === "?" || name === id) {
            if (name && name.toLowerCase() === id.toLowerCase() && /^[a-z0-9_-]+$/.test(name))
                name = name.charAt(0).toUpperCase() + name.slice(1);
            else
                name = String(title || "").trim() || id || "?";
        }
        return name;
    }

    function secondaryNameFor(appId, title) {
        var webWin = root.webWindows[String(appId || "")];
        if ((root.isWebWindowAppId(appId) || webWin) && webWin && webWin.url) {
            var url = String(webWin.url || "").trim();
            if (url.length > 0)
                return url;
        }
        var primary = root.primaryNameFor(appId, title);
        var winTitle = String(title || "").trim();
        if (winTitle.length > 0 && winTitle !== primary)
            return winTitle;
        return "";
    }

    function urlHost(url) {
        var m = String(url || "").match(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/([^\/:?#]+)/);
        if (!m)
            return "";
        var host = String(m[1] || "").replace(/^www\./i, "");
        return host;
    }

    function tabTitleFor(item) {
        if (!item)
            return "";
        var id = String(item.appId || "");
        var webWin = root.webWindows[id];
        if (root.isWebWindowAppId(id) || webWin) {
            var t = String(item.title || (webWin && webWin.title) || "").trim();
            if (t.length > 0)
                return t;
            var host = root.urlHost(webWin && webWin.url);
            if (host.length > 0)
                return host;
            var fallback = root.appDisplayName(id, "");
            if (fallback && fallback !== "?")
                return fallback;
            return root.isWebBrowserAppId(id) ? root.tr("New tab") : (id || "?");
        }
        return root.primaryNameFor(id, item.title || "");
    }

    function tabUrlFor(item) {
        var webWin = item ? root.webWindows[String(item.appId || "")] : null;
        return webWin && webWin.url ? String(webWin.url) : "";
    }

    function appIconSource(appId, title) {
        root.webRevision;
        var id = String(appId || "");
        if (id.indexOf("bitcubo-web-app-") === 0 && id.indexOf("bitcubo-web-app-site-") !== 0) {
            var installedId = Paths.moddedAppId(id);
            var installedEntry = DesktopEntries.heuristicLookup(installedId);
            if (installedEntry) {
                var installedIcon = Paths.getAppIcon(installedId, installedEntry);
                if (installedIcon)
                    return IconThemeService.bareIcon(installedIcon);
            }
        }
        var webWindow = root.webWindows[id];
        if (webWindow && webWindow.favicon_path) {
            var faviconPath = String(webWindow.favicon_path);
            if (faviconPath.length > 0)
                return faviconPath.startsWith("file://") ? faviconPath : ("file://" + faviconPath);
        }
        if (root.isWebWindowAppId(appId)) {
            var brandEntry = DesktopEntries.heuristicLookup("bitcubo-web");
            var brandIcon = Paths.getAppIcon("bitcubo-web", brandEntry);
            if (brandIcon)
                return IconThemeService.bareIcon(brandIcon);
        }
        var effective = Paths.moddedAppId(appId || "");
        var coreIcon = AppSearchService.windowIcon(appId || "", {
            "title": title || ""
        });
        if (coreIcon)
            return IconThemeService.bareIcon(coreIcon);
        var entry = DesktopEntries.heuristicLookup(effective);
        return IconThemeService.bareIcon(Paths.getAppIcon(effective, entry));
    }

    function installAsApp(appId, title) {
        if (!appId)
            return;
        var args = [root.webCli, "install-window", String(appId)];
        if (title && String(title).trim().length > 0)
            args.push("--name", String(title).trim());
        Quickshell.execDetached(args);
    }

    function openNewBrowserWindow() {
        Quickshell.execDetached([root.webCli, "open", "chrome://newtab/"]);
    }

    function openNewTab() {
        if (root.pendingNewTab)
            return;
        var before = ({});
        var wins = (NiriService && NiriService.windows) ? NiriService.windows : [];
        for (var i = 0; i < wins.length; i++)
            before[String(wins[i].id)] = true;
        root.pendingNewTabBeforeIds = before;
        root.pendingNewTab = true;
        pendingNewTabTimer.restart();
        Quickshell.execDetached([root.webCli, "open", "chrome://newtab/"]);
    }

    function checkPendingNewTab() {
        if (!root.pendingNewTab || !NiriService)
            return;
        var wins = NiriService.windows || [];
        var newWin = null;
        for (var i = 0; i < wins.length; i++) {
            var w = wins[i];
            if (root.pendingNewTabBeforeIds[String(w.id)])
                continue;
            if (!root.isWebBrowserAppId(w.app_id || ""))
                continue;
            newWin = w;
            break;
        }
        if (!newWin)
            return;
        pendingNewTabTimer.stop();
        root.pendingNewTab = false;
        root.pendingMoveWindowId = newWin.id;
        pendingMoveTimer.restart();
    }

    function finishPendingNewTabMove() {
        var winId = root.pendingMoveWindowId;
        root.pendingMoveWindowId = -1;
        if (winId < 0)
            return;
        var count = root.buildNiriModel().tiledCount;
        var targetIndex = Math.max(1, count);
        var cmd = "niri msg action focus-window --id " + String(winId)
            + " && niri msg action move-column-to-index " + String(targetIndex);
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    function appDisplayName(appId, title) {
        var effective = Paths.moddedAppId(appId || "");
        var entry = DesktopEntries.heuristicLookup(effective);
        var name = Paths.getAppName(effective, entry);
        return name || appId || "?";
    }

    function focusWindowId(id) {
        if (id === undefined || id === null || id === "")
            return;
        NiriService.focusWindow(id);
    }

    function niriActionOnWindow(windowId, action) {
        if (windowId === undefined || windowId === null || windowId === "")
            return;
        var cmd = "niri msg action focus-window --id " + String(windowId)
            + " && niri msg action " + action;
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    function niriActionDirect(args) {
        Quickshell.execDetached(["niri", "msg", "action"].concat(args));
    }

    function outputLogicalForWindow(win) {
        if (!win || !NiriService)
            return null;
        var outs = NiriService.outputs || {};
        var allWs = NiriService.allWorkspaces || [];
        var ws = null;
        for (var i = 0; i < allWs.length; i++) {
            if (String(allWs[i].id) === String(win.workspace_id)) {
                ws = allWs[i];
                break;
            }
        }
        if (!ws || !ws.output)
            return null;
        var out = outs[ws.output];
        if (!out || !out.logical)
            return null;
        return out.logical;
    }

    function barEdge() {
        return String((root.axis && root.axis.edge)
            || (root.surfaceContext && root.surfaceContext.axis && root.surfaceContext.axis.edge)
            || "top");
    }

    function workAreaForWindow(win) {
        var logical = root.outputLogicalForWindow(win);
        if (!logical)
            return null;
        var w = Number(logical.width);
        var h = Number(logical.height);
        var edge = root.barEdge();
        var thickness = Number((root.surfaceContext && root.surfaceContext.thickness) || root.barThickness || 0);
        if (thickness > 0) {
            if (edge === "top" || edge === "bottom")
                h = Math.max(0, h - thickness);
            else
                w = Math.max(0, w - thickness);
        }
        return {
            "width": w,
            "height": h
        };
    }

    function windowState(win) {
        var st = {
            "floating": !!(win && win.is_floating),
            "fullscreen": false,
            "edgeMax": false,
            "columnMax": false
        };
        if (!win)
            return st;
        var logical = root.outputLogicalForWindow(win);
        if (!logical || !win.layout || !win.layout.tile_size)
            return st;
        var tw = Number(win.layout.tile_size[0]);
        var th = Number(win.layout.tile_size[1]);
        var ow = Number(logical.width);
        var oh = Number(logical.height);
        if (ow > 0 && oh > 0) {
            var area = root.workAreaForWindow(win);
            var aw = area ? Number(area.width) : ow;
            var ah = area ? Number(area.height) : oh;
            st.fullscreen = tw >= ow - 0.75 && th >= oh - 0.75;
            // niri 26.04 does not expose maximize flags in its JSON IPC. A
            // window maximized to edges fills the work area: full width and
            // full work-area height (no vertical gaps). A maximized column
            // keeps the gaps, and fullscreen covers the whole output.
            st.edgeMax = !st.fullscreen
                && tw >= aw - 2.5
                && Math.abs(th - ah) <= 4.5
                && th < oh - 0.75;
            st.columnMax = !st.fullscreen && !st.edgeMax && tw >= aw * 0.92;
        }
        return st;
    }

    function activeWindowForItem(item) {
        var wins = (item && item.windows) || [];
        if (wins.length === 0)
            return null;
        for (var i = 0; i < wins.length; i++) {
            if (String(wins[i].id) === String(item.activeWindowId))
                return wins[i];
        }
        for (var j = 0; j < wins.length; j++) {
            if (wins[j].is_focused)
                return wins[j];
        }
        return wins[0];
    }

    function isColumnTabbed(item) {
        var wins = (item && item.windows) || [];
        if (wins.length <= 1)
            return false;
        var logical = root.outputLogicalForWindow(wins[0]);
        if (!logical || !logical.height)
            return false;
        var threshold = Number(logical.height) * 0.6;
        for (var i = 0; i < wins.length; i++) {
            var th = wins[i].layout && wins[i].layout.tile_size ? Number(wins[i].layout.tile_size[1]) : 0;
            if (th <= threshold)
                return false;
        }
        return true;
    }

    function otherWorkspacesForItem(item) {
        var win = root.activeWindowForItem(item);
        if (!win || !NiriService)
            return [];
        var allWs = NiriService.allWorkspaces || [];
        var cur = null;
        for (var i = 0; i < allWs.length; i++) {
            if (String(allWs[i].id) === String(win.workspace_id)) {
                cur = allWs[i];
                break;
            }
        }
        if (!cur)
            return [];
        var list = [];
        for (var j = 0; j < allWs.length; j++) {
            var ws = allWs[j];
            if (String(ws.id) === String(cur.id) || ws.output !== cur.output)
                continue;
            list.push(ws);
        }
        list.sort(function(a, b) {
            return (a.idx || 0) - (b.idx || 0);
        });
        return list;
    }

    function screenCount() {
        if (!NiriService || !NiriService.outputs)
            return 0;
        return Object.keys(NiriService.outputs).length;
    }

    function expelWindow(windowId) {
        if (windowId === undefined || windowId === null || windowId === "")
            return;
        root.niriActionDirect(["consume-or-expel-window-right", "--id", String(windowId)]);
    }

    function closeAllWindows(item) {
        var wins = (item && item.windows) || [];
        if (wins.length === 0)
            return;
        var parts = [];
        for (var i = 0; i < wins.length; i++)
            parts.push("niri msg action close-window --id " + String(wins[i].id));
        Quickshell.execDetached(["sh", "-c", parts.join("; ")]);
    }

    function screenshotWindow(windowId) {
        if (windowId === undefined || windowId === null || windowId === "")
            return;
        root.niriActionDirect(["screenshot-window", "--id", String(windowId)]);
    }

    function buildPreviewInfo(cell) {
        if (!cell || !cell.cellData)
            return null;
        var d = cell.cellData;
        if (cell.cellKind === "pin") {
            var pinAppId = String(d.appId || "");
            var pinWindow = root.findAppWindow(pinAppId);
            if (pinWindow) {
                return {
                    "kind": "window",
                    "appId": String(pinWindow.app_id || pinAppId),
                    "windowId": pinWindow.id,
                    "count": 0,
                    "isPin": true,
                    "pinAppId": pinAppId
                };
            }
            return {
                "kind": "pin",
                "appId": pinAppId,
                "windowId": null,
                "count": 0,
                "isPin": true,
                "pinAppId": pinAppId
            };
        }
        var active = root.activeWindowForItem(d);
        if (!active)
            return null;
        return {
            "kind": "window",
            "appId": String(active.app_id || d.appId || ""),
            "windowId": active.id,
            "count": d.count || 1,
            "isPin": false,
            "pinAppId": ""
        };
    }

    function capturePreviewAnchor(cell) {
        if (!cell)
            return;
        var p = null;
        if (root.surfaceContext && typeof root.surfaceContext.screenPoint === "function")
            p = root.surfaceContext.screenPoint(cell, cell.width / 2, cell.height / 2);
        if (!p) {
            var local = cell.mapToItem(null, cell.width / 2, cell.height / 2);
            p = Qt.point((root.parentScreen?.x ?? 0) + local.x, (root.parentScreen?.y ?? 0) + local.y);
        }
        root.previewAnchorPoint = Qt.point(Number(p.x), Number(p.y));
    }

    function cancelHidePreview() {
        previewHideTimer.stop();
    }

    function scheduleHidePreview(delay) {
        if (!root.previewRendered && !root.previewActive)
            return;
        previewHideTimer.interval = delay;
        previewHideTimer.restart();
    }

    function showPreviewNow(cell) {
        if (!cell || !cell.cellData)
            return;
        var info = root.buildPreviewInfo(cell);
        if (!info) {
            root.closePreview();
            return;
        }
        root.capturePreviewAnchor(cell);
        root.previewCell = cell;
        root.previewInfo = info;
        root.previewActive = true;
        previewCloseTimer.stop();
        previewHideTimer.stop();
        previewRevealTimer.stop();
        const wasRendered = root.previewRendered;
        root.previewRendered = true;
        if (wasRendered) {
            root.previewReveal = true;
        } else {
            root.previewReveal = false;
            previewRevealTimer.restart();
        }
    }

    function closePreview() {
        root.previewActive = false;
        root.previewReveal = false;
        previewShowTimer.stop();
        if (!root.previewRendered) {
            root.previewInfo = null;
            root.previewCell = null;
            root.previewCardHovered = false;
            previewCloseTimer.stop();
            return;
        }
        previewCloseTimer.restart();
    }

    function dismissPreviewImmediate() {
        previewShowTimer.stop();
        previewHideTimer.stop();
        previewRevealTimer.stop();
        previewCloseTimer.stop();
        root.previewActive = false;
        root.previewReveal = false;
        root.previewRendered = false;
        root.previewInfo = null;
        root.previewCell = null;
        root.previewCardHovered = false;
    }

    function suppressPreviewForCell(cell) {
        if (cell)
            root.previewSuppressedCell = cell;
        previewShowTimer.stop();
        root.cancelHidePreview();
        if (root.previewActive || root.previewRendered)
            root.closePreview();
    }

    function handleCellEntered(cell) {
        if (!cell || root.dragging)
            return;
        if (root.previewSuppressedCell === cell)
            return;
        root.cancelHidePreview();
        root.hoveredCell = cell;
        if (root.previewRendered && root.previewActive) {
            if (root.previewCell !== cell)
                root.showPreviewNow(cell);
            return;
        }
        if (root.previewRendered && root.previewCell === cell && !root.previewActive) {
            root.previewActive = true;
            root.previewReveal = true;
            previewCloseTimer.stop();
            previewRevealTimer.stop();
            return;
        }
        root.previewCell = cell;
        root.capturePreviewAnchor(cell);
        previewShowTimer.restart();
    }

    function handleCellExited(cell) {
        if (!cell)
            return;
        if (root.previewSuppressedCell === cell)
            root.previewSuppressedCell = null;
        if (root.hoveredCell === cell)
            root.hoveredCell = null;
        previewShowTimer.stop();
        if (root.hoveredCell)
            return;
        if (!root.previewRendered && !root.previewActive) {
            root.previewCell = null;
            return;
        }
        if (!root.previewCardHovered)
            root.scheduleHidePreview(280);
    }

    function previewCardHoverChanged(hovered) {
        root.previewCardHovered = hovered;
        if (hovered) {
            root.cancelHidePreview();
            if (root.previewRendered && !root.previewActive && root.previewInfo && root.previewCell) {
                root.previewActive = true;
                root.previewReveal = true;
                previewCloseTimer.stop();
                previewRevealTimer.stop();
            }
            return;
        }
        if (!root.hoveredCell && root.previewActive)
            root.scheduleHidePreview(200);
    }

    function previewActivate() {
        var info = root.previewInfo;
        var win = root.previewWindowRef;
        if (info && info.kind === "window" && win)
            root.focusWindowId(win.id);
        else if (info && info.pinAppId)
            root.activatePinned(info.pinAppId);
        root.closePreview();
    }

    function previewToggleMaximize() {
        var win = root.previewWindowRef;
        if (!win)
            return;
        root.niriActionOnWindow(win.id, "maximize-window-to-edges");
        root.closePreview();
    }

    function previewCloseWindow() {
        var win = root.previewWindowRef;
        if (!win)
            return;
        root.closePreview();
        root.niriActionDirect(["close-window", "--id", String(win.id)]);
    }

    function previewOpenMenu() {
        var cell = root.previewCell;
        if (!cell || !cell.cellData)
            return;
        root.openCellMenu(cell, cell.cellData, cell.cellKind);
    }

    readonly property var previewWindowRef: {
        var info = root.previewInfo;
        if (!info || info.windowId === null || info.windowId === undefined)
            return null;
        var wins = (typeof NiriService !== "undefined" && NiriService && NiriService.windows) ? NiriService.windows : [];
        for (var i = 0; i < wins.length; i++) {
            if (String(wins[i].id) === String(info.windowId))
                return wins[i];
        }
        return null;
    }

    readonly property string previewTitle: {
        var info = root.previewInfo;
        if (!info)
            return "";
        if (info.kind === "window") {
            var w = root.previewWindowRef;
            var appId = info.appId || "";
            var winTitle = w ? (w.title || "") : "";
            if (root.isWebWindowAppId(appId) || root.webWindows[String(appId)]) {
                return root.tabTitleFor({
                    "appId": appId,
                    "title": winTitle
                });
            }
            return root.primaryNameFor(appId, winTitle);
        }
        return root.primaryNameFor(info.appId || "", "");
    }

    readonly property string previewSubtitle: {
        var info = root.previewInfo;
        if (!info)
            return "";
        if (info.kind === "window") {
            var w = root.previewWindowRef;
            return root.secondaryNameFor(info.appId || "", w ? (w.title || "") : "");
        }
        return "";
    }

    readonly property string previewIconSource: {
        root.webRevision;
        root.desktopRevision;
        var info = root.previewInfo;
        if (!info)
            return "";
        var w = root.previewWindowRef;
        return root.appIconSource(info.appId || "", w ? (w.title || "") : "");
    }

    readonly property bool previewIsWindow: !!(root.previewInfo && root.previewInfo.kind === "window")
    readonly property bool previewIsPinOnly: !!(root.previewInfo && root.previewInfo.kind === "pin")
    readonly property int previewIconRequestPx: DCommonCommon.Paths.iconSourceSize(root.previewIconSource, 28, Screen.devicePixelRatio || 1, 1)
    readonly property bool previewMaximized: {
        var w = root.previewWindowRef;
        return w ? root.windowState(w).edgeMax : false;
    }

    readonly property var previewScreen: root.parentScreen ? root.parentScreen : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property real previewPadding: Theme.spacingM
    readonly property real previewContentWidth: root.previewCardWidth - root.previewPadding * 2
    readonly property real previewInfoHeight: 46
    readonly property real previewActionHeight: 34
    readonly property real previewCardHeight: root.previewPadding * 2 + root.previewInfoHeight + Theme.spacingM + root.previewActionHeight
    readonly property real previewEdgeReserve: {
        var thickness = Number((root.surfaceContext && root.surfaceContext.thickness) || root.barThickness || 0);
        return thickness > 0 ? thickness : 36;
    }
    readonly property real previewGap: Theme.spacingS + 2
    readonly property real previewMargin: Theme.spacingM
    readonly property real previewCardX: {
        var screen = root.previewScreen;
        if (!screen)
            return 0;
        var edge = root.barEdge();
        var p = root.previewAnchorPoint;
        var w = root.previewCardWidth;
        var margin = root.previewMargin;
        var gap = root.previewEdgeReserve / 2 + root.previewGap;
        if (edge === "left")
            return Math.max(margin, Math.min(screen.width - w - margin, p.x + gap));
        if (edge === "right")
            return Math.max(margin, Math.min(screen.width - w - margin, p.x - gap - w));
        return Math.max(margin, Math.min(screen.width - w - margin, p.x - w / 2));
    }
    readonly property real previewCardY: {
        var screen = root.previewScreen;
        if (!screen)
            return 0;
        var edge = root.barEdge();
        var p = root.previewAnchorPoint;
        var h = root.previewCardHeight;
        var margin = root.previewMargin;
        var gap = root.previewEdgeReserve / 2 + root.previewGap;
        if (edge === "bottom")
            return Math.max(margin, Math.min(screen.height - h - margin, p.y - gap - h));
        if (edge === "left" || edge === "right")
            return Math.max(margin, Math.min(screen.height - h - margin, p.y - h / 2));
        return Math.max(margin, Math.min(screen.height - h - margin, p.y + gap));
    }

    function findAppWindow(appId) {
        var target = Paths.moddedAppId(appId || "");
        var wins = NiriService.windows || [];
        var best = null;
        var bestScore = -1;
        for (var i = 0; i < wins.length; i++) {
            var w = wins[i];
            var wid = Paths.moddedAppId(w.app_id || "");
            if (wid !== target && w.app_id !== appId)
                continue;
            var ts = w.focus_timestamp;
            var ft = ts ? (ts.secs || 0) * 1000000000 + (ts.nanos || 0) : 0;
            var score = (w.is_focused ? 1e30 : 0) + ft;
            if (score > bestScore) {
                bestScore = score;
                best = w;
            }
        }
        return best;
    }

    function launchApp(appId) {
        if (!appId)
            return;
        var effective = Paths.moddedAppId(appId);
        var entry = DesktopEntries.heuristicLookup(effective);
        if (entry) {
            SessionService.launchDesktopEntry(entry);
            return;
        }
        Quickshell.execDetached(["gtk-launch", appId]);
    }

    function activatePinned(appId) {
        if (!appId)
            return;
        var w = findAppWindow(appId);
        if (w) {
            focusWindowId(w.id);
            return;
        }
        launchApp(appId);
    }

    function isPinnedApp(appId) {
        var pins = SessionData.barPinnedApps || [];
        return pins.indexOf(appId) !== -1;
    }

    function pinApp(appId) {
        if (!appId || isPinnedApp(appId))
            return;
        var pins = (SessionData.barPinnedApps || []).slice();
        pins.push(appId);
        SessionData.setBarPinnedApps(pins);
    }

    function unpinApp(appId) {
        var pins = (SessionData.barPinnedApps || []).filter(function(p) {
            return p !== appId;
        });
        SessionData.setBarPinnedApps(pins);
    }

    function openCellMenu(cellItem, data, kind) {
        if (!cellItem || !data)
            return;
        if (root.hoveredCell === cellItem)
            root.previewSuppressedCell = cellItem;
        root.dismissPreviewImmediate();
        var p = cellItem.mapToItem(null, cellItem.width / 2, cellItem.height);
        cellMenu.targetData = data;
        cellMenu.targetKind = kind;
        cellMenu.openFromBar({
            "x": p.x + (root.parentScreen?.x ?? 0),
            "y": p.y + (root.parentScreen?.y ?? 0),
            "edge": root.axis?.edge ?? "top",
            "isVertical": root.axis?.isVertical ?? false,
            "screen": root.parentScreen
        });
    }

    function activateColumn(item) {
        if (!item || !item.activeWindowId)
            return;
        if (!item.focused) {
            focusWindowId(item.activeWindowId);
            return;
        }
        if (item.windows && item.windows.length > 1) {
            var idx = -1;
            for (var i = 0; i < item.windows.length; i++) {
                if (item.windows[i].id === item.activeWindowId) {
                    idx = i;
                    break;
                }
            }
            var next = item.windows[(idx + 1) % item.windows.length];
            if (next)
                focusWindowId(next.id);
        }
    }

    function closeColumn(item) {
        if (!item || !item.activeWindowId)
            return;
        Quickshell.execDetached(["niri", "msg", "action", "close-window", "--id", String(item.activeWindowId)]);
    }

    function beginPress(kind, index, x) {
        root.pressKind = kind;
        root.pressIndex = index;
        root.pressX = x;
        root.dragging = false;
        root.dragKind = "";
        root.dragIndex = -1;
        root.dropSlot = -1;
    }

    function updatePress(kind, index, x) {
        if (root.pressKind === "" || root.pressKind !== kind || root.pressIndex !== index)
            return;
        var canDrag = false;
        if (kind === "pin") {
            canDrag = true;
        } else if (kind === "run") {
            var item = root.tabItems[index];
            canDrag = !!(item && item.draggable);
        }
        if (!root.dragging) {
            if (!canDrag || Math.abs(x - root.pressX) < 6)
                return;
            root.dragging = true;
            root.dragKind = kind;
            root.dragIndex = index;
        }
        var slot = root.computeDropSlot(kind, x);
        root.dropSlot = slot;
        root.dropMarkerX = root.computeDropMarkerX(kind, slot);
    }

    function cancelPress() {
        root.pressKind = "";
        root.pressIndex = -1;
        root.pressX = 0;
        root.dragging = false;
        root.dragKind = "";
        root.dragIndex = -1;
        root.dropSlot = -1;
    }

    function computeDropSlot(kind, x) {
        var count = kind === "pin" ? root.pinModel.length : tabsModel.count;
        var rep = kind === "pin" ? root.pinsRep : root.runsRep;
        if (!rep || count <= 0)
            return 0;
        for (var i = 0; i < count; i++) {
            var cell = rep.itemAt(i);
            if (!cell)
                continue;
            var center = cell.mapToItem(root.barRowItem, cell.width / 2, cell.height / 2).x;
            if (x < center)
                return i;
        }
        return count;
    }

    function computeDropMarkerX(kind, slot) {
        var count = kind === "pin" ? root.pinModel.length : tabsModel.count;
        var rep = kind === "pin" ? root.pinsRep : root.runsRep;
        if (!rep || !root.barRowItem || count <= 0)
            return 0;
        if (slot <= 0) {
            var first = rep.itemAt(0);
            return first ? first.mapToItem(root.barRowItem, 0, 0).x - 1 : 0;
        }
        if (slot >= count) {
            var last = rep.itemAt(count - 1);
            return last ? last.mapToItem(root.barRowItem, last.width, 0).x + 1 : 0;
        }
        var prev = rep.itemAt(slot - 1);
        var next = rep.itemAt(slot);
        if (!prev || !next)
            return 0;
        var a = prev.mapToItem(root.barRowItem, prev.width, 0).x;
        var b = next.mapToItem(root.barRowItem, 0, 0).x;
        return (a + b) / 2;
    }

    function finishDrag() {
        if (!root.dragging) {
            root.cancelPress();
            return;
        }
        var kind = root.dragKind;
        var from = root.dragIndex;
        var slot = root.dropSlot;
        var count = kind === "pin" ? root.pinModel.length : tabsModel.count;
        if (slot < 0)
            slot = from + 1;
        var to = slot > from ? slot - 1 : slot;
        if (to < 0)
            to = 0;
        if (to >= count)
            to = count - 1;
        if (to !== from) {
            if (kind === "pin")
                reorderPins(from, to);
            else if (kind === "run")
                moveNiriColumn(from, to);
        }
        root.cancelPress();
    }

    function reorderPins(from, to) {
        var order = [];
        for (var i = 0; i < root.pinModel.length; i++)
            order.push(root.pinModel[i].appId);
        if (from < 0 || from >= order.length || to < 0 || to >= order.length)
            return;
        var moved = order.splice(from, 1)[0];
        order.splice(to, 0, moved);
        SessionData.setBarPinnedApps(order);
    }

    function moveNiriColumn(from, to) {
        var items = root.tabItems || [];
        var item = items[from];
        if (!item || !item.draggable || !item.activeWindowId)
            return;
        var targetIndex = to + 1;
        var cmd = "niri msg action focus-window --id " + String(item.activeWindowId) + " && niri msg action move-column-to-index " + String(targetIndex);
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    function scrollTabsTo(x) {
        var flick = root.tabFlickableRef;
        var anim = root.tabScrollAnimation;
        if (!flick || !anim)
            return;
        var maxX = Math.max(0, flick.contentWidth - flick.width);
        var target = Math.max(0, Math.min(maxX, x));
        if (Math.abs(target - flick.contentX) < 0.5)
            return;
        anim.stop();
        anim.target = flick;
        anim.property = "contentX";
        anim.from = flick.contentX;
        anim.to = target;
        anim.start();
    }

    function scrollTabsBy(delta) {
        var flick = root.tabFlickableRef;
        if (!flick)
            return;
        scrollTabsTo(flick.contentX + delta);
    }

    function revealTabIndex(index) {
        var flick = root.tabFlickableRef;
        if (!flick || !root.runsRep)
            return;
        if (index < 0 || index >= tabsModel.count)
            return;
        var cell = root.runsRep.itemAt(index);
        if (!cell)
            return;
        var x = cell.mapToItem(flick.contentItem, 0, 0).x;
        var w = cell.width;
        var left = flick.contentX;
        var right = left + flick.width;
        var margin = 10;
        if (x < left + margin)
            scrollTabsTo(x - margin);
        else if (x + w > right - margin)
            scrollTabsTo(x + w - flick.width + margin);
    }

    function revealActiveTab() {
        for (var i = 0; i < root.tabItems.length; i++) {
            if (root.tabItems[i].focused) {
                revealTabIndex(i);
                break;
            }
        }
    }

    component TaskCell: Item {
        id: cell

        property var cellData: null
        property string cellKind: "run"
        property int cellIndex: -1

        readonly property bool isPin: cellKind === "pin"
        readonly property bool focused: !isPin && !!cellData && cellData.focused === true
        readonly property bool hovered: cellHover.hovered
        readonly property bool draggingSelf: root.dragging && root.dragKind === cellKind && root.dragIndex === cellIndex
        readonly property var pinWindow: isPin && cellData ? root.findAppWindow(cellData.appId) : null
        readonly property bool pinFocused: !!(pinWindow && pinWindow.is_focused)

        signal activated()
        signal middleClicked()
        signal rightClicked(var item)

        readonly property string titleText: isPin ? "" : root.tabTitleFor(cellData)
        readonly property string iconSource: {
            root.desktopRevision;
            root.webRevision;
            return root.appIconSource(cellData ? cellData.appId : "", cellData ? cellData.title : "");
        }
        readonly property int iconRequestPx: DCommonCommon.Paths.iconSourceSize(iconSource, cell.isPin ? root.iconPx : root.tabIconPx, Screen.devicePixelRatio || 1, 1)
        readonly property real titleWidth: Math.min(root.tabMaxTitleWidth, Math.max(12, titleMetrics.advanceWidth))
        readonly property real runWidth: Math.max(root.tabMinWidth, Math.min(root.tabMaxWidth, root.tabCloseWidth + root.tabIconPx + 26 + titleWidth))
        readonly property string fallbackLetter: {
            var name = root.isPin ? root.appDisplayName(cellData ? cellData.appId : "") : root.tabTitleFor(cellData);
            return name.length > 0 ? name.charAt(0).toUpperCase() : "?";
        }

        width: isPin ? root.pinCellW : runWidth
        height: root.cellH
        scale: draggingSelf ? 0.96 : (hovered && !isPin ? 1.015 : 1)
        opacity: draggingSelf ? 0.35 : 1

        Behavior on scale {
            NumberAnimation {
                duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 80
            }
        }

        Behavior on width {
            enabled: !root.dragging
            NumberAnimation {
                duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
            }
        }

        StyledTextMetrics {
            id: titleMetrics
            font: titleLabel.font
            text: cell.titleText
        }

        HoverHandler {
            id: cellHover
            onHoveredChanged: {
                if (hovered)
                    root.handleCellEntered(cell);
                else
                    root.handleCellExited(cell);
            }
        }

        Rectangle {
            id: tabBackground
            anchors.fill: parent
            anchors.topMargin: cell.isPin ? Math.round((cell.height - root.iconPx - 8) / 2) : 1
            anchors.bottomMargin: cell.isPin ? Math.round((cell.height - root.iconPx - 8) / 2) : 1
            anchors.leftMargin: cell.isPin ? 0 : 1
            anchors.rightMargin: cell.isPin ? 0 : 1
            radius: Math.min(Theme.cornerRadiusM || 10, Math.round(cell.height * 0.32))
            color: cell.isPin
                ? (cell.hovered || cell.pinFocused ? Theme.withAlpha(Theme.surfaceText, 0.08) : "transparent")
                : (cell.focused ? Theme.selectedContainer : (cell.hovered ? Theme.withAlpha(Theme.surfaceText, 0.07) : "transparent"))
            border.width: cell.focused ? 1 : 0
            border.color: Theme.withAlpha(Theme.primary, 0.35)

            Behavior on color {
                ColorAnimation {
                    duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
                }
            }
        }

        Item {
            id: iconBox
            visible: cell.isPin
            anchors.centerIn: parent
            width: root.iconPx
            height: root.iconPx

            IconImage {
                id: pinIconImg
                anchors.centerIn: parent
                width: root.iconPx
                height: root.iconPx
                source: cell.iconSource
                backer.sourceSize: Qt.size(cell.iconRequestPx, cell.iconRequestPx)
                smooth: true
                mipmap: true
                asynchronous: true
                visible: status === Image.Ready
            }

            StyledText {
                anchors.centerIn: parent
                visible: !pinIconImg.visible
                text: cell.fallbackLetter
                font.pixelSize: 11
                font.weight: Font.Medium
                color: cell.pinFocused ? Theme.onSelectedContainer : Theme.surfaceText
            }

            Rectangle {
                visible: cell.pinWindow !== null
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: -5
                width: 4
                height: 4
                radius: 2
                color: cell.pinFocused ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.45)
            }
        }

        Row {
            id: tabContent
            visible: !cell.isPin
            z: 1
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 4
            spacing: 6

            Item {
                id: tabIconBox
                anchors.verticalCenter: parent.verticalCenter
                width: root.tabIconPx
                height: root.tabIconPx

                IconImage {
                    id: tabIconImg
                    anchors.centerIn: parent
                    width: root.tabIconPx
                    height: root.tabIconPx
                    source: cell.iconSource
                    backer.sourceSize: Qt.size(cell.iconRequestPx, cell.iconRequestPx)
                    smooth: true
                    mipmap: true
                    asynchronous: true
                    visible: status === Image.Ready
                }

                StyledText {
                    anchors.centerIn: parent
                    visible: !tabIconImg.visible
                    text: cell.fallbackLetter
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    color: cell.focused ? Theme.onSelectedContainer : Theme.surfaceText
                }

                Rectangle {
                    visible: !!cell.cellData && (cell.cellData.count || 1) > 1
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: -3
                    anchors.topMargin: -3
                    width: 13
                    height: 13
                    radius: 6.5
                    color: Theme.primary
                    z: 2

                    StyledText {
                        anchors.centerIn: parent
                        text: cell.cellData && cell.cellData.count > 9 ? "9+" : String(cell.cellData ? cell.cellData.count : "")
                        font.pixelSize: 8
                        font.weight: Font.Bold
                        color: Theme.onPrimary
                    }
                }
            }

            StyledText {
                id: titleLabel
                anchors.verticalCenter: parent.verticalCenter
                width: cell.titleWidth
                text: cell.titleText
                font.pixelSize: Math.max(12, Theme.fontSizeSmall)
                font.weight: cell.focused ? Theme.fontWeightMedium : Theme.fontWeight
                color: cell.focused ? Theme.onSelectedContainer : Theme.surfaceText
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
                maximumLineCount: 1
                horizontalAlignment: Text.AlignLeft
            }

            Item {
                id: closeButton
                anchors.verticalCenter: parent.verticalCenter
                width: root.tabCloseWidth
                height: root.tabCloseWidth
                opacity: (cell.hovered || cell.focused) && !root.dragging ? 1 : 0
                enabled: opacity > 0.05
                scale: closeMouse.containsMouse ? 1.08 : 1

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: closeMouse.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                        }
                    }
                }

                DIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: 13
                    color: cell.focused ? Theme.onSelectedContainer : Theme.surfaceText
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => mouse.accepted = true
                    onClicked: mouse => {
                        mouse.accepted = true;
                        root.suppressPreviewForCell(cell);
                        root.closeColumn(cell.cellData);
                    }
                }
            }
        }

        Rectangle {
            visible: cell.focused && !cell.isPin
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            width: Math.min(34, Math.max(14, cell.width * 0.28))
            height: 2
            radius: 1
            color: Theme.primary
            opacity: 0.95
            z: 2
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            z: 0
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            property bool pressActive: false

            function rowX(mouse) {
                var p = cell.mapToItem(root.barRowItem, mouse.x, mouse.y);
                return p.x;
            }

            onPressed: mouse => {
                if (mouse.button === Qt.LeftButton) {
                    root.suppressPreviewForCell(cell);
                    pressActive = true;
                    root.beginPress(cell.cellKind, cell.cellIndex, rowX(mouse));
                }
            }

            onPositionChanged: mouse => {
                if (!pressActive || !(mouse.buttons & Qt.LeftButton))
                    return;
                root.updatePress(cell.cellKind, cell.cellIndex, rowX(mouse));
            }

            onReleased: mouse => {
                if (mouse.button !== Qt.LeftButton)
                    return;
                var wasDragging = root.dragging;
                pressActive = false;
                if (wasDragging) {
                    root.finishDrag();
                    return;
                }
                root.cancelPress();
                if (contains(Qt.point(mouse.x, mouse.y)))
                    cell.activated();
            }

            onCanceled: {
                pressActive = false;
                root.cancelPress();
            }

            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton) {
                    root.suppressPreviewForCell(cell);
                    cell.middleClicked();
                } else if (mouse.button === Qt.RightButton) {
                    root.suppressPreviewForCell(cell);
                    cell.rightClicked(cell);
                }
            }
        }
    }
    DContextMenu {
        id: cellMenu

        property var targetData: null
        property string targetKind: ""

        layerNamespace: "dms:bitcubo-tabs-menu"
        minMenuWidth: 340
        menuItems: {
            var items = [];
            var d = cellMenu.targetData;
            if (!d)
                return items;
            if (cellMenu.targetKind === "pin") {
                items.push({
                    "type": "item",
                    "icon": "open_in_new",
                    "text": root.tr("Open %1", root.appDisplayName(d.appId, "")),
                    "action": () => root.launchApp(d.appId)
                });
                items.push({
                    "type": "separator"
                });
                items.push({
                    "type": "item",
                    "icon": "keep_off",
                    "text": root.tr("Unpin from Bar"),
                    "action": () => root.unpinApp(d.appId)
                });
                return items;
            }
            var wins = d.windows || [];
            for (var i = 0; i < wins.length; i++) {
                const win = wins[i];
                items.push({
                    "type": "item",
                    "icon": "open_in_full",
                    "text": (win.title || root.appDisplayName(win.app_id || "", "")) + (win.is_focused ? "  •" : ""),
                    "action": () => root.focusWindowId(win.id)
                });
            }
            if (wins.length > 1)
                items.push({
                    "type": "separator"
                });

            var activeWin = root.activeWindowForItem(d);
            if (activeWin) {
                var winId = activeWin.id;
                var st = root.windowState(activeWin);
                var floating = st.floating || d.floating === true;
                var pinned = root.isPinnedApp(d.appId || "");
                var webWindowAppId = String(activeWin.app_id || d.appId || "");

                if (root.isInstallableWebAppId(webWindowAppId)) {
                    items.push({
                        "type": "item",
                        "icon": "add_to_home_screen",
                        "text": root.tr("Install as app"),
                        "action": () => root.installAsApp(webWindowAppId, activeWin.title || d.title || "")
                    });
                    items.push({
                        "type": "separator"
                    });
                }

                items.push({
                    "type": "item",
                    "icon": st.edgeMax ? "width_normal" : "open_in_full",
                    "text": st.edgeMax ? root.tr("Restore app") : root.tr("Maximize app"),
                    "action": () => root.niriActionOnWindow(winId, "maximize-window-to-edges")
                });

                if (!floating) {
                    items.push({
                        "type": "item",
                        "icon": st.columnMax ? "width_normal" : "view_column",
                        "text": st.columnMax ? root.tr("Restore column") : root.tr("Maximize column"),
                        "action": () => root.niriActionOnWindow(winId, "maximize-column")
                    });
                    items.push({
                        "type": "item",
                        "icon": st.fullscreen ? "fullscreen_exit" : "fullscreen",
                        "text": st.fullscreen ? root.tr("Exit fullscreen") : root.tr("Fullscreen"),
                        "action": () => root.niriActionOnWindow(winId, "fullscreen-window")
                    });
                    items.push({
                        "type": "item",
                        "icon": "picture_in_picture",
                        "text": root.tr("Float window"),
                        "action": () => root.niriActionOnWindow(winId, "toggle-window-floating")
                    });
                    if (wins.length > 1) {
                        var tabbed = root.isColumnTabbed(d);
                        items.push({
                            "type": "item",
                            "icon": tabbed ? "view_agenda" : "tab",
                            "text": tabbed ? root.tr("Return to stacked") : root.tr("Show as tabs"),
                            "action": () => root.niriActionOnWindow(winId, "toggle-column-tabbed-display")
                        });
                        items.push({
                            "type": "item",
                            "icon": "view_column",
                            "text": root.tr("Move window to new column"),
                            "action": () => root.expelWindow(winId)
                        });
                    }
                    items.push({
                        "type": "separator"
                    });
                    items.push({
                        "type": "item",
                        "icon": "arrow_back",
                        "text": root.tr("Move column left"),
                        "action": () => root.niriActionOnWindow(winId, "move-column-left")
                    });
                    items.push({
                        "type": "item",
                        "icon": "arrow_forward",
                        "text": root.tr("Move column right"),
                        "action": () => root.niriActionOnWindow(winId, "move-column-right")
                    });
                    items.push({
                        "type": "item",
                        "icon": "center_focus_strong",
                        "text": root.tr("Center column"),
                        "action": () => root.niriActionOnWindow(winId, "center-column")
                    });
                } else {
                    items.push({
                        "type": "item",
                        "icon": st.fullscreen ? "fullscreen_exit" : "fullscreen",
                        "text": st.fullscreen ? root.tr("Exit fullscreen") : root.tr("Fullscreen"),
                        "action": () => root.niriActionOnWindow(winId, "fullscreen-window")
                    });
                    items.push({
                        "type": "item",
                        "icon": "view_column",
                        "text": root.tr("Tile into column"),
                        "action": () => root.niriActionOnWindow(winId, "toggle-window-floating")
                    });
                    items.push({
                        "type": "item",
                        "icon": "center_focus_strong",
                        "text": root.tr("Center window"),
                        "action": () => root.niriActionOnWindow(winId, "center-column")
                    });
                }

                var wsTargets = root.otherWorkspacesForItem(d);
                if (wsTargets.length > 0) {
                    items.push({
                        "type": "separator"
                    });
                    for (var wi = 0; wi < wsTargets.length; wi++) {
                        const ws = wsTargets[wi];
                        const wsLabel = ws.name ? ws.name : root.tr("Workspace %1", ws.idx);
                        const wsRef = String(ws.idx);
                        const moveAction = floating
                            ? ("move-window-to-workspace " + wsRef + " --focus false")
                            : ("move-column-to-workspace " + wsRef + " --focus false");
                        items.push({
                            "type": "item",
                            "icon": "desktop_windows",
                            "text": root.tr("Move to %1", wsLabel),
                            "action": () => root.niriActionOnWindow(winId, moveAction)
                        });
                    }
                }
                if (root.screenCount() > 1) {
                    items.push({
                        "type": "item",
                        "icon": "desktop_windows",
                        "text": root.tr("Move to next monitor"),
                        "action": () => root.niriActionOnWindow(winId, floating ? "move-window-to-monitor-next" : "move-column-to-monitor-next")
                    });
                }

                items.push({
                    "type": "separator"
                });
                items.push({
                    "type": "item",
                    "icon": "photo_camera",
                    "text": root.tr("Capture window"),
                    "action": () => root.screenshotWindow(winId)
                });
                items.push({
                    "type": "item",
                    "icon": "add",
                    "text": root.tr("New window"),
                    "action": () => {
                        if (root.isWebWindowAppId(webWindowAppId))
                            root.openNewBrowserWindow();
                        else
                            root.launchApp(d.appId);
                    }
                });
                items.push({
                    "type": "item",
                    "icon": pinned ? "keep_off" : "push_pin",
                    "text": pinned ? root.tr("Unpin from Bar") : root.tr("Pin to Bar"),
                    "action": () => {
                        if (pinned)
                            root.unpinApp(d.appId);
                        else
                            root.pinApp(d.appId);
                    }
                });
                items.push({
                    "type": "item",
                    "icon": "close",
                    "text": root.tr("Close window"),
                    "isDestructive": true,
                    "action": () => root.closeColumn(d)
                });
                if (wins.length > 1) {
                    items.push({
                        "type": "item",
                        "icon": "close",
                        "text": root.tr("Close all windows"),
                        "isDestructive": true,
                        "action": () => root.closeAllWindows(d)
                    });
                }
            }
            return items;
        }
        onOpenStateChanged: {
            const screenName = root.parentScreen?.name;
            if (!screenName)
                return;
            if (openState)
                TrayMenuManager.registerMenu(screenName, cellMenu.contextWindow);
            else
                TrayMenuManager.unregisterMenu(screenName);
        }
        Component.onDestruction: {
            if (openState && root.parentScreen?.name)
                TrayMenuManager.unregisterMenu(root.parentScreen.name);
        }
    }

    component PreviewActionButton: Rectangle {
        id: actionButton
        property string iconName: ""
        property string label: ""
        property bool destructive: false
        signal clicked()

        radius: Theme.cornerRadiusS
        color: actionMouse.containsMouse
            ? Theme.withAlpha(actionButton.destructive ? Theme.error : Theme.onSurface, 0.10)
            : (actionButton.destructive ? Theme.withAlpha(Theme.error, 0.08) : Theme.chipSurface)
        border.width: actionButton.destructive ? 0 : Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, 0.35)
        scale: actionMouse.pressed ? Theme.pressScale : 1

        Behavior on color {
            ColorAnimation {
                duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
            }
        }

        Row {
            anchors.centerIn: parent
            spacing: actionButton.label.length > 0 ? 6 : 0

            DIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: actionButton.iconName
                size: Theme.iconSizeSmall
                color: actionButton.destructive ? Theme.error : Theme.onSurface
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: actionButton.label.length > 0
                text: actionButton.label
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
                color: actionButton.destructive ? Theme.error : Theme.onSurface
            }
        }

        MouseArea {
            id: actionMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actionButton.clicked()
        }
    }

    PanelWindow {
        id: previewWindow

        screen: root.previewScreen
        visible: root.previewRendered
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "bitcubo-tabs-preview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors {
            top: true
            left: true
        }
        margins.left: Math.round(root.previewCardX)
        margins.top: Math.round(root.previewCardY)
        implicitWidth: root.previewCardWidth
        implicitHeight: root.previewCardHeight

        WindowBlur {
            targetWindow: previewWindow
            surfaceColor: previewCard.color
            blurEnabled: root.previewReveal
            blurWidth: previewCard.width
            blurHeight: previewCard.height
            blurRadius: Theme.windowRadius
        }

        Rectangle {
            id: previewCard
            x: 0
            y: 0
            width: root.previewCardWidth
            height: root.previewCardHeight
            radius: Theme.windowRadius
            color: Theme.floatingSurface
            border.width: BlurService.borderWidth
            border.color: BlurService.borderColor
            opacity: root.previewReveal ? 1 : 0
            scale: root.previewReveal ? 1 : 0.95
            transformOrigin: Item.Center

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
                }
            }

            HoverHandler {
                id: previewCardHover
                onHoveredChanged: root.previewCardHoverChanged(hovered)
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                cursorShape: root.previewIsWindow ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.previewActivate()
                onWheel: wheel => wheel.accepted = true
            }

            Column {
                id: previewContent
                x: root.previewPadding
                y: root.previewPadding
                width: root.previewContentWidth
                spacing: Theme.spacingM

                Item {
                    width: parent.width
                    height: root.previewInfoHeight

                    Rectangle {
                        id: previewAppIconBox
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 46
                        height: 46
                        radius: Theme.cornerRadiusM
                        color: Theme.chipSurface
                        border.width: Theme.outlineWidth
                        border.color: Theme.withAlpha(Theme.outline, 0.35)

                        IconImage {
                            id: previewSmallIcon
                            anchors.centerIn: parent
                            width: 28
                            height: 28
                            source: root.previewIconSource
                            backer.sourceSize: Qt.size(root.previewIconRequestPx, root.previewIconRequestPx)
                            smooth: true
                            mipmap: true
                            asynchronous: true
                            visible: status === Image.Ready
                        }

                        StyledText {
                            anchors.centerIn: parent
                            visible: !previewSmallIcon.visible
                            text: {
                                var n = root.previewTitle || "?";
                                return n.charAt(0).toUpperCase();
                            }
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Theme.fontWeightMedium
                            color: Theme.surfaceText
                        }
                    }

                    Rectangle {
                        id: previewCountBadge
                        visible: root.previewIsWindow && root.previewInfo && root.previewInfo.count > 1
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(24, countLabel.implicitWidth + 14)
                        height: 24
                        radius: height / 2
                        color: Theme.chipSurface
                        border.width: Theme.outlineWidth
                        border.color: Theme.withAlpha(Theme.outline, 0.35)

                        StyledText {
                            id: countLabel
                            anchors.centerIn: parent
                            text: root.previewInfo ? String(root.previewInfo.count) : ""
                            font.pixelSize: Theme.fontSizeXSmall
                            font.weight: Font.Bold
                            color: Theme.onSurface
                        }
                    }

                    Column {
                        anchors.left: previewAppIconBox.right
                        anchors.leftMargin: Theme.spacingM
                        anchors.right: previewCountBadge.visible ? previewCountBadge.left : parent.right
                        anchors.rightMargin: previewCountBadge.visible ? Theme.spacingS : 0
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        StyledText {
                            width: parent.width
                            text: root.previewTitle
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Theme.fontWeightMedium
                            color: Theme.onSurface
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        StyledText {
                            width: parent.width
                            visible: text.length > 0
                            text: root.previewSubtitle
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: root.previewActionHeight

                    PreviewActionButton {
                        id: previewMaxButton
                        visible: root.previewIsWindow
                        anchors.left: parent.left
                        anchors.right: previewCloseButton.left
                        anchors.rightMargin: Theme.spacingS
                        anchors.verticalCenter: parent.verticalCenter
                        height: root.previewActionHeight
                        iconName: root.previewMaximized ? "width_normal" : "open_in_full"
                        label: root.previewMaximized ? root.tr("Restore app") : root.tr("Maximize app")
                        onClicked: root.previewToggleMaximize()
                    }

                    PreviewActionButton {
                        id: previewCloseButton
                        visible: root.previewIsWindow
                        anchors.right: previewMoreButton.left
                        anchors.rightMargin: Theme.spacingS
                        anchors.verticalCenter: parent.verticalCenter
                        width: 92
                        height: root.previewActionHeight
                        iconName: "close"
                        label: root.tr("Close")
                        destructive: true
                        onClicked: root.previewCloseWindow()
                    }

                    PreviewActionButton {
                        visible: root.previewIsPinOnly
                        anchors.left: parent.left
                        anchors.right: previewMoreButton.left
                        anchors.rightMargin: Theme.spacingS
                        anchors.verticalCenter: parent.verticalCenter
                        height: root.previewActionHeight
                        iconName: "open_in_new"
                        label: root.tr("Open")
                        onClicked: root.previewActivate()
                    }

                    PreviewActionButton {
                        id: previewMoreButton
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: root.previewActionHeight
                        iconName: "more_horiz"
                        label: ""
                        Accessible.name: root.tr("More options")
                        onClicked: root.previewOpenMenu()
                    }
                }
            }
        }
    }

    horizontalBarPill: Component {
        Item {
            id: barItem

            implicitWidth: row.implicitWidth
            implicitHeight: row.implicitHeight

            Component.onCompleted: {
                root.barRowItem = barItem;
                root.tabScrollAnimation = tabsScrollAnim;
            }
            Component.onDestruction: {
                if (root.barRowItem === barItem)
                    root.barRowItem = null;
                if (root.tabScrollAnimation === tabsScrollAnim)
                    root.tabScrollAnimation = null;
            }

            NumberAnimation {
                id: tabsScrollAnim
                duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                easing.type: Easing.OutCubic
            }

            Row {
                id: row
                spacing: 0

                // Workspace dots: discretos, sem pill; o ativo alonga em cor de destaque.
                Row {
                    id: workspaceDotsRow
                    visible: root.showWorkspaceDots
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Repeater {
                        model: root.workspaceEntries

                        delegate: Item {
                            id: workspaceDot
                            required property var modelData
                            required property int index

                            readonly property bool active: workspaceModel.isActive(modelData)

                            width: active ? 16 : 10
                            height: root.cellH

                            Behavior on width {
                                NumberAnimation {
                                    duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
                                }
                            }

                            Rectangle {
                                id: workspaceDotShape
                                anchors.centerIn: parent
                                width: workspaceDot.active ? 16 : (dotMouse.containsMouse ? 8 : 4)
                                height: 4
                                radius: 2
                                color: workspaceDot.active
                                    ? Theme.primary
                                    : Theme.withAlpha(Theme.surfaceText, dotMouse.containsMouse ? 0.58 : 0.32)

                                Behavior on width {
                                    NumberAnimation {
                                        duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
                                    }
                                }

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
                                    }
                                }
                            }

                            MouseArea {
                                id: dotMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: workspaceModel.switchTo(workspaceDot.modelData)
                                onWheel: wheel => {
                                    wheel.accepted = true;
                                    workspaceModel.handleWheel(wheel);
                                }
                            }
                        }
                    }
                }

                Item {
                    visible: root.showWorkspaceDots && (root.pinModel.length > 0 || tabsModel.count > 0)
                    width: visible ? 10 : 0
                    height: row.height

                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: Math.round(row.height * 0.42)
                        radius: 1
                        color: Theme.withAlpha(Theme.outline, 0.55)
                    }
                }

                // Faixa rolável de pinned apps + abas abertas.
                Item {
                    id: tabViewport
                    width: Math.min(tabsContentRow.implicitWidth, root.tabMaxAreaWidth)
                    height: row.height
                    clip: true

                    Flickable {
                        id: tabsFlickable
                        anchors.fill: parent
                        contentWidth: tabsContentRow.implicitWidth
                        contentHeight: height
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.HorizontalFlick

                        Component.onCompleted: {
                            root.tabFlickableRef = tabsFlickable;
                            Qt.callLater(root.revealActiveTab);
                        }
                        Component.onDestruction: {
                            if (root.tabFlickableRef === tabsFlickable)
                                root.tabFlickableRef = null;
                        }

                        Row {
                            id: tabsContentRow
                            spacing: 2
                            width: implicitWidth
                            height: tabsFlickable.height

                            Row {
                                id: pinsRow
                                visible: root.pinModel.length > 0
                                spacing: 2

                                Repeater {
                                    id: pinsRepeater
                                    model: root.pinModel

                                    Component.onCompleted: root.pinsRep = pinsRepeater
                                    Component.onDestruction: {
                                        if (root.pinsRep === pinsRepeater)
                                            root.pinsRep = null;
                                    }

                                    delegate: TaskCell {
                                        cellData: modelData
                                        cellKind: "pin"
                                        cellIndex: index
                                        onActivated: root.activatePinned(modelData.appId)
                                        onRightClicked: item => root.openCellMenu(item, modelData, "pin")
                                    }
                                }
                            }

                            Item {
                                visible: root.pinModel.length > 0 && tabsModel.count > 0
                                width: visible ? 10 : 0
                                height: tabsFlickable.height

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 1
                                    height: Math.round(tabsFlickable.height * 0.42)
                                    radius: 1
                                    color: Theme.withAlpha(Theme.outline, 0.55)
                                }
                            }

                            Row {
                                id: runsRow
                                visible: tabsModel.count > 0
                                spacing: 2

                                Repeater {
                                    id: runsRepeater
                                    model: tabsModel

                                    Component.onCompleted: root.runsRep = runsRepeater
                                    Component.onDestruction: {
                                        if (root.runsRep === runsRepeater)
                                            root.runsRep = null;
                                    }

                                    delegate: TaskCell {
                                        readonly property var tabData: root.tabItemsByKey[model.tabKey]
                                        cellData: tabData
                                        cellKind: "run"
                                        cellIndex: root.indexOfTabKey(model.tabKey)
                                        onActivated: root.activateColumn(cellData)
                                        onMiddleClicked: root.closeColumn(cellData)
                                        onRightClicked: item => root.openCellMenu(item, cellData, "run")
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: tabsFlickable.contentWidth > tabViewport.width && tabsFlickable.contentX > 1
                        anchors.left: parent.left
                        width: 18
                        height: parent.height
                        z: 6
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop {
                                position: 0
                                color: Theme.withAlpha(Theme.surfaceContainer, 0.72)
                            }
                            GradientStop {
                                position: 1
                                color: "transparent"
                            }
                        }
                    }

                    Rectangle {
                        visible: tabsFlickable.contentWidth > tabViewport.width && tabsFlickable.contentX < Math.max(0, tabsFlickable.contentWidth - tabViewport.width - 1)
                        anchors.right: parent.right
                        width: 18
                        height: parent.height
                        z: 6
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop {
                                position: 0
                                color: "transparent"
                            }
                            GradientStop {
                                position: 1
                                color: Theme.withAlpha(Theme.surfaceContainer, 0.72)
                            }
                        }
                    }

                    WheelHandler {
                        onWheel: wheel => {
                            var delta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
                            root.scrollTabsBy(-delta * 0.8);
                            wheel.accepted = true;
                        }
                    }
                }

                Item {
                    id: newTabButton
                    width: root.plusButtonWidth
                    height: row.height
                    Accessible.name: root.tr("New tab")

                    Rectangle {
                        id: plusBackground
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        radius: 9
                        color: plusMouse.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.09) : "transparent"
                        scale: plusMouse.pressed ? Theme.pressScale : (plusMouse.containsMouse ? 1.04 : 1)

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
                            }
                        }

                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
                            }
                        }

                        DIcon {
                            anchors.centerIn: parent
                            name: "add"
                            size: 18
                            color: plusMouse.containsMouse ? Theme.primary : Theme.surfaceText
                        }
                    }

                    MouseArea {
                        id: plusMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openNewTab()
                    }
                }
            }

            Rectangle {
                id: dropMarker
                visible: root.dragging
                x: Math.round(root.dropMarkerX - width / 2)
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: Math.round(root.cellH * 0.72)
                radius: 1.5
                color: Theme.primary
                z: 20

                Behavior on x {
                    enabled: !Theme.reduceMotion
                    NumberAnimation {
                        duration: Theme.expressiveDurations.expressiveFastSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
                    }
                }
            }
        }
    }
}
