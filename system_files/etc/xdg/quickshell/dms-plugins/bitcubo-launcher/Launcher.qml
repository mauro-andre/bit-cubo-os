import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins

// Bit Cubo Launcher — our applications + web apps + files launcher.
PluginComponent {
    id: root

    layerNamespacePlugin: "bitcubo-launcher"

    readonly property string webCli: Quickshell.env("BITCUBO_WEB_CLI") || "bitcubo-web"
    readonly property string pwaListCli: "/usr/libexec/bit-cubo/pwa-list.sh"
    readonly property string pwaOpenCli: "/usr/libexec/bit-cubo/pwa-open.sh"

    property bool launcherOpen: false
    property bool launcherRendered: false
    property bool launcherReveal: false
    property string mode: "all"
    property string query: ""
    property var nativeApps: []
    property var webApps: []
    property var results: []
    property int selectedIndex: 0
    property int fileSearchToken: 0
    property bool fileSearching: false

    property bool contextOpen: false
    property var contextItem: null
    property var contextActions: []
    property real contextX: 0
    property real contextY: 0

    property var pendingUninstall: null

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
        var value = isPt ? I18n.trFor("bitcuboLauncher", term) : term;
        for (var j = 0; j < args.length; j++)
            value = value.arg(args[j]);
        return value;
    }

    function isWebDesktopId(id) {
        var s = String(id || "");
        if (s.indexOf("bitcubo-web-app-") === 0 || s.indexOf("chrome-") === 0)
            return true;
        for (var i = 0; i < root.webApps.length; i++) {
            var w = root.webApps[i];
            if (!w)
                continue;
            if (w.desktop_id === s || w.id === s || w.wm_class === s)
                return true;
        }
        return false;
    }

    function refreshNativeApps() {
        var apps = [];
        try {
            if (typeof AppSearchService !== "undefined" && typeof AppSearchService.getVisibleApplications === "function")
                apps = AppSearchService.getVisibleApplications() || [];
        } catch (e) {
            apps = [];
        }
        root.nativeApps = apps.filter(function(app) {
            return app && app.name && !root.isWebDesktopId(app.id || app.execString || app.exec || "");
        });
        root.rebuildResults();
    }

    function refreshWebApps() {
        if (webAppsProcess.running)
            return;
        webAppsProcess.running = true;
    }

    function refreshData() {
        refreshWebApps();
        refreshNativeApps();
    }

    function normalize(s) {
        return String(s || "").toLowerCase();
    }

    function appMatches(app, q) {
        if (!app)
            return false;
        if (!q)
            return true;
        var hay = normalize([
            app.name, app.comment, app.genericName, app.id, app.execString,
            Array.isArray(app.keywords) ? app.keywords.join(" ") : ""
        ].join(" "));
        return hay.indexOf(q) !== -1;
    }

    function appScore(app, q) {
        if (!q)
            return 0;
        var name = normalize(app.name);
        if (name === q)
            return 1000;
        if (name.indexOf(q) === 0)
            return 900;
        if (name.indexOf(q) !== -1)
            return 700;
        var comment = normalize(app.comment);
        if (comment.indexOf(q) !== -1)
            return 400;
        return 100;
    }

    function webAppToItem(app) {
        var icon = app.icon || "";
        var iconValue = "material:apps";
        if (icon.length > 0)
            iconValue = icon.charAt(0) === "/" ? "image:" + icon : icon;
        return {
            kind: "web",
            id: app.id || app.desktop_id || app.name,
            name: app.name || "",
            subtitle: app.url || tr("Web app"),
            badge: tr("Web app"),
            iconValue: iconValue,
            webApp: app
        };
    }

    function nativeAppToItem(app) {
        var id = app.id || app.execString || app.exec || "";
        return {
            kind: "app",
            id: id,
            name: app.name || id,
            subtitle: app.comment || tr("App"),
            badge: tr("App"),
            iconValue: app.icon || id || "material:apps",
            app: app
        };
    }

    function fileHitToItem(hit) {
        var path = String(hit.id || "");
        var name = path.substring(path.lastIndexOf("/") + 1) || path;
        var dir = path.substring(0, path.lastIndexOf("/")) || "/";
        var isDir = !!(hit.locations && hit.locations.doc_type && hit.locations.doc_type.dir);
        return {
            kind: "file",
            id: path,
            name: name,
            subtitle: dir,
            badge: isDir ? tr("Folder") : tr("File"),
            iconValue: isDir ? "material:folder" : "material:description",
            file: { path: path, is_dir: isDir }
        };
    }

    function rebuildResults() {
        if (!root.launcherOpen)
            return;
        const q = normalize(root.query.trim());
        root.contextOpen = false;
        if (root.mode === "files") {
            root.scheduleFileSearch(q);
            return;
        }
        var out = [];
        if (root.mode === "all" || root.mode === "apps") {
            var apps = root.nativeApps.filter(function(app) { return appMatches(app, q); });
            apps.sort(function(a, b) {
                return (appScore(b, q) - appScore(a, q)) || String(a.name || "").localeCompare(String(b.name || ""));
            });
            for (var i = 0; i < apps.length; i++)
                out.push(nativeAppToItem(apps[i]));
        }
        if (root.mode === "all" || root.mode === "webapps") {
            var webs = root.webApps.filter(function(app) {
                if (!app || !app.name)
                    return false;
                if (!q)
                    return true;
                var hay = normalize([app.name, app.url, app.id, app.desktop_id, app.slug].join(" "));
                return hay.indexOf(q) !== -1;
            });
            webs.sort(function(a, b) {
                var an = normalize(a.name), bn = normalize(b.name);
                var ascore = an === q ? 1000 : an.indexOf(q) === 0 ? 900 : an.indexOf(q) !== -1 ? 700 : 100;
                var bscore = bn === q ? 1000 : bn.indexOf(q) === 0 ? 900 : bn.indexOf(q) !== -1 ? 700 : 100;
                return (bscore - ascore) || an.localeCompare(bn);
            });
            for (var j = 0; j < webs.length; j++)
                out.push(webAppToItem(webs[j]));
        }
        root.results = out;
        root.selectedIndex = 0;
        if (resultsList) {
            resultsList.currentIndex = 0;
            resultsList.resetScroll();
        }
    }

    function scheduleFileSearch(q) {
        root.fileSearchToken++;
        const token = root.fileSearchToken;
        root.contextOpen = false;
        if (q.length < 2) {
            root.fileSearching = false;
            root.results = [];
            root.selectedIndex = 0;
            return;
        }
        root.fileSearching = true;
        root.results = [];
        root.selectedIndex = 0;
        if (typeof DSearchService === "undefined") {
            root.fileSearching = false;
            return;
        }
        DSearchService.ensureChecked();
        DSearchService.search(q, { limit: 20, fuzzy: true, sort: "score", desc: true }, function(response) {
            if (token !== root.fileSearchToken || !root.launcherOpen || root.mode !== "files")
                return;
            root.fileSearching = false;
            var out = [];
            var hits = (response && response.result && response.result.hits) ? response.result.hits : [];
            for (var i = 0; i < hits.length; i++) {
                if (hits[i] && hits[i].id)
                    out.push(fileHitToItem(hits[i]));
            }
            root.results = out;
            root.selectedIndex = 0;
            if (resultsList) {
                resultsList.currentIndex = 0;
                resultsList.resetScroll();
            }
        });
    }

    function setMode(newMode) {
        if (root.mode === newMode)
            return;
        root.mode = newMode;
        root.query = "";
        if (searchField) {
            searchField.text = "";
            searchField.forceActiveFocus();
        }
        root.rebuildResults();
    }

    function onQueryEdited(text) {
        if (root.query === text)
            return;
        root.query = text;
        root.rebuildResults();
    }

    function moveSelection(delta) {
        if (!root.results || root.results.length === 0)
            return;
        var n = root.results.length;
        root.selectedIndex = (root.selectedIndex + delta + n) % n;
        if (resultsList) {
            resultsList.currentIndex = root.selectedIndex;
            resultsList.revealIndex(root.selectedIndex);
        }
    }

    function activateItem(item) {
        if (!item)
            return;
        root.contextOpen = false;
        root.pendingUninstall = null;
        if (item.kind === "app" && item.app) {
            SessionService.launchDesktopEntry(item.app);
        } else if (item.kind === "web" && item.webApp) {
            var app = item.webApp;
            if (app.source === "bitcubo-web" && app.slug)
                Quickshell.execDetached([root.webCli, "app", String(app.slug)]);
            else
                Quickshell.execDetached([root.pwaOpenCli, String(app.desktop_id || app.id)]);
        } else if (item.kind === "file" && item.file) {
            Quickshell.execDetached(["xdg-open", String(item.file.path)]);
        }
        root.closeLauncher();
    }

    function activateSelected() {
        if (root.results.length > 0)
            root.activateItem(root.results[Math.max(0, Math.min(root.selectedIndex, root.results.length - 1))]);
    }

    function openLauncher() {
        closeTimer.stop();
        openRevealTimer.stop();
        const wasRendered = root.launcherRendered;
        root.launcherOpen = true;
        root.launcherRendered = true;
        root.mode = "all";
        root.query = "";
        root.contextOpen = false;
        root.pendingUninstall = null;
        if (wasRendered)
            root.launcherReveal = true;
        else {
            root.launcherReveal = false;
            openRevealTimer.restart();
        }
        if (searchField) {
            searchField.text = "";
            searchField.forceActiveFocus();
        }
        root.refreshData();
        root.rebuildResults();
    }

    function closeLauncher() {
        if (!root.launcherOpen && !root.launcherRendered)
            return;
        root.launcherOpen = false;
        root.launcherReveal = false;
        root.contextOpen = false;
        root.pendingUninstall = null;
        openRevealTimer.stop();
        if (root.launcherRendered)
            closeTimer.restart();
    }

    function toggleLauncher() {
        if (root.launcherOpen)
            root.closeLauncher();
        else
            root.openLauncher();
    }

    function isPinned(desktopId) {
        if (!desktopId || typeof SessionData === "undefined" || !Array.isArray(SessionData.barPinnedApps))
            return false;
        return SessionData.barPinnedApps.indexOf(desktopId) !== -1;
    }

    function togglePin(item) {
        if (!item)
            return;
        var desktopId = item.kind === "web"
            ? String((item.webApp && (item.webApp.desktop_id || item.webApp.id)) || "")
            : String(item.app && (item.app.id || item.app.execString) || "");
        if (!desktopId || typeof SessionData === "undefined")
            return;
        var pins = (SessionData.barPinnedApps || []).slice();
        if (pins.indexOf(desktopId) !== -1)
            pins = pins.filter(function(p) { return p !== desktopId; });
        else
            pins.push(desktopId);
        SessionData.setBarPinnedApps(pins);
    }

    function openContextMenu(item, x, y) {
        if (!item)
            return;
        root.contextItem = item;
        var actions = [];
        actions.push({ id: "open", label: tr("Open"), icon: "launch" });
        if (item.kind === "app" || item.kind === "web") {
            var desktopId = item.kind === "web"
                ? String((item.webApp && (item.webApp.desktop_id || item.webApp.id)) || "")
                : String(item.app && (item.app.id || item.app.execString) || "");
            if (desktopId) {
                actions.push({
                    id: "pin",
                    label: isPinned(desktopId) ? tr("Unpin from Bit Cubo Tasks") : tr("Pin to Bit Cubo Tasks"),
                    icon: isPinned(desktopId) ? "keep_off" : "push_pin"
                });
            }
        }
        if (item.kind === "web" && item.webApp && item.webApp.source === "bitcubo-web") {
            actions.push({ id: "uninstall", label: tr("Uninstall"), icon: "delete", destructive: true });
        }
        root.contextActions = actions;
        root.contextX = Math.max(8, Math.min(x, overlayRoot.width - 276));
        root.contextY = Math.max(8, Math.min(y, overlayRoot.height - 210));
        root.contextOpen = true;
    }

    function runContextAction(actionId) {
        var item = root.contextItem;
        if (!item)
            return;
        root.contextOpen = false;
        if (actionId === "open") {
            root.activateItem(item);
        } else if (actionId === "pin") {
            root.togglePin(item);
        } else if (actionId === "uninstall") {
            root.pendingUninstall = item;
        }
    }

    function confirmUninstall() {
        var item = root.pendingUninstall;
        if (!item || !item.webApp)
            return;
        var app = item.webApp;
        var desktopId = String(app.desktop_id || app.id || "");
        if (desktopId && typeof SessionData !== "undefined" && Array.isArray(SessionData.barPinnedApps)) {
            var pins = SessionData.barPinnedApps.filter(function(p) { return p !== desktopId; });
            if (pins.length !== SessionData.barPinnedApps.length)
                SessionData.setBarPinnedApps(pins);
        }
        Quickshell.execDetached([root.webCli, "uninstall", String(app.slug || app.id)]);
        root.pendingUninstall = null;
        refreshTimer.restart();
    }

    function handleEscape() {
        if (root.contextOpen) {
            root.contextOpen = false;
            return;
        }
        if (root.pendingUninstall) {
            root.pendingUninstall = null;
            return;
        }
        root.closeLauncher();
    }

    Process {
        id: webAppsProcess
        command: [root.pwaListCli]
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
                        console.warn("bitcuboLauncher: invalid pwa-list JSON:", e);
                    }
                }
                root.webApps = items;
                root.refreshNativeApps();
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                root.refreshNativeApps();
        }
    }

    Timer {
        id: openRevealTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (root.launcherOpen)
                root.launcherReveal = true;
        }
    }

    Timer {
        id: closeTimer
        interval: (Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects) + 20
        repeat: false
        onTriggered: {
            if (root.launcherOpen)
                return;
            root.launcherRendered = false;
            root.launcherReveal = false;
        }
    }

    Timer {
        id: refreshTimer
        interval: 450
        repeat: false
        onTriggered: {
            root.refreshWebApps();
            if (typeof AppSearchService !== "undefined" && typeof AppSearchService.refreshApplications === "function")
                AppSearchService.refreshApplications();
        }
    }

    Timer {
        id: openRefreshTimer
        interval: 10000
        repeat: true
        running: root.launcherOpen
        onTriggered: root.refreshWebApps()
    }

    onLauncherOpenChanged: {
        if (launcherOpen) {
            root.refreshData();
            root.rebuildResults();
            Qt.callLater(() => {
                if (searchField)
                    searchField.forceActiveFocus();
            });
        }
    }

    Component.onCompleted: {
        refreshTimer.restart();
    }

    component FilterChip: Rectangle {
        id: chip
        property string label: ""
        property bool active: false
        signal clicked()
        height: 32
        width: labelText.implicitWidth + 28
        radius: height / 2
        color: active
            ? Theme.primary
            : (chipMouse.containsMouse ? Theme.withAlpha(Theme.onSurface, 0.08) : Theme.chipSurface)
        border.width: active ? 0 : 1
        border.color: Theme.outlineVariant
        scale: chipMouse.pressed ? Theme.pressScale : 1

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

        StyledText {
            id: labelText
            anchors.centerIn: parent
            text: chip.label
            font.pixelSize: Theme.fontSizeSmall
            font.weight: chip.active ? Theme.fontWeightMedium : Font.Normal
            color: chip.active ? Theme.onPrimary : Theme.onSurfaceVariant

            Behavior on color {
                ColorAnimation {
                    duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                }
            }
        }
        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    component OverlayButton: Rectangle {
        id: button
        property string label: ""
        property bool primary: true
        signal clicked()
        width: Math.max(96, buttonLabel.implicitWidth + 32)
        height: 38
        radius: Theme.cornerRadiusS
        color: primary
            ? (buttonMouse.containsMouse ? Theme.withAlpha(Theme.primary, 0.9) : Theme.primary)
            : (buttonMouse.containsMouse ? Theme.withAlpha(Theme.onSurface, 0.10) : Theme.chipSurface)
        scale: buttonMouse.pressed ? Theme.pressScale : 1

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

        StyledText {
            id: buttonLabel
            anchors.centerIn: parent
            text: button.label
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Theme.fontWeightMedium
            color: button.primary ? Theme.onPrimary : Theme.onSurface
        }
        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    PanelWindow {
        id: launcherWindow

        screen: root.parentScreen ? root.parentScreen : Quickshell.screens[0]
        visible: root.launcherRendered
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "bitcubo-launcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusiveZone: -1
        WlrLayershell.keyboardFocus: root.launcherOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        anchors {
            left: true
            right: true
            top: true
            bottom: true
        }

        Item {
            id: overlayRoot
            anchors.fill: parent
            focus: root.launcherOpen
            enabled: root.launcherOpen

            Rectangle {
                id: backdrop
                anchors.fill: parent
                color: Theme.backdropColor
                opacity: root.launcherReveal ? Theme.scrimAlpha : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: {
                    if (root.contextOpen) {
                        root.contextOpen = false;
                        return;
                    }
                    if (root.pendingUninstall) {
                        root.pendingUninstall = null;
                        return;
                    }
                    root.closeLauncher();
                }
            }

            Rectangle {
                id: launcherCard
                anchors.centerIn: parent
                width: Math.min(760, parent.width - 48)
                height: Math.min(640, parent.height - 80)
                radius: Theme.windowRadius
                color: Theme.surfaceContainerHigh
                border.width: Theme.outlineWidth
                border.color: Theme.outlineVariant
                opacity: root.launcherReveal ? 1 : 0
                scale: root.launcherReveal ? 1 : 0.955
                transformOrigin: Item.Center

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveEffects
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.expressiveCurves.expressiveEffects
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
                    }
                }

                transform: Translate {
                    id: cardTranslate
                    y: root.launcherReveal ? 0 : 18

                    Behavior on y {
                        NumberAnimation {
                            duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastSpatial
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.expressiveCurves.expressiveFastSpatial
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: mouse => mouse.accepted = true
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: Theme.spacingL
                    spacing: Theme.spacingM

                    DSearchField {
                        id: searchField
                        width: parent.width
                        placeholderText: root.tr("Search apps and web apps…")
                        color: Theme.surfaceContainerHighest
                        usePopupTransparency: false
                        ignoreUpDownKeys: true
                        onTextEdited: root.onQueryEdited(text)
                        onAccepted: root.activateSelected()
                        Keys.onDownPressed: root.moveSelection(1)
                        Keys.onUpPressed: root.moveSelection(-1)
                        Keys.onEscapePressed: event => {
                            root.handleEscape();
                            event.accepted = true;
                        }
                    }

                    Row {
                        spacing: Theme.spacingS
                        FilterChip { label: root.tr("All"); active: root.mode === "all"; onClicked: root.setMode("all") }
                        FilterChip { label: root.tr("Apps"); active: root.mode === "apps"; onClicked: root.setMode("apps") }
                        FilterChip { label: root.tr("Web Apps"); active: root.mode === "webapps"; onClicked: root.setMode("webapps") }
                        FilterChip { label: root.tr("Files"); active: root.mode === "files"; onClicked: root.setMode("files") }
                    }

                    Item {
                        width: parent.width
                        height: Math.max(120, parent.height - searchField.height - 32 - footerText.implicitHeight - Theme.spacingM * 3)

                        DListView {
                            id: resultsList
                            anchors.fill: parent
                            clip: true
                            spacing: 2
                            model: root.results
                            currentIndex: root.selectedIndex
                            highlightFollowsCurrentItem: false
                            visible: root.results.length > 0

                            delegate: Rectangle {
                                id: resultRow
                                required property var modelData
                                required property int index

                                width: resultsList.width
                                height: 62
                                radius: Theme.cornerRadiusS
                                color: index === root.selectedIndex ? Theme.selectedContainer : (rowMouse.containsMouse ? Theme.withAlpha(Theme.onSurface, 0.06) : "transparent")

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.expressiveCurves.expressiveFastEffects
                                    }
                                }

                                AppIconRenderer {
                                    id: resultIcon
                                    anchors.left: parent.left
                                    anchors.leftMargin: Theme.spacingS
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 36
                                    height: 36
                                    iconSize: 36
                                    iconValue: resultRow.modelData.iconValue || "material:apps"
                                    fallbackText: resultRow.modelData.name ? resultRow.modelData.name.charAt(0).toUpperCase() : "?"
                                    fallbackRadius: Theme.cornerRadiusS
                                    fallbackBackgroundColor: Theme.primaryContainer
                                    fallbackTextColor: Theme.onPrimaryContainer
                                    iconColor: Theme.onSurface
                                }

                                Column {
                                    anchors.left: resultIcon.right
                                    anchors.leftMargin: Theme.spacingM
                                    anchors.right: badge.left
                                    anchors.rightMargin: Theme.spacingS
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2

                                    StyledText {
                                        width: parent.width
                                        text: resultRow.modelData.name || ""
                                        font.pixelSize: Theme.fontSizeMedium
                                        font.weight: Theme.fontWeightMedium
                                        color: Theme.onSurface
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    StyledText {
                                        width: parent.width
                                        text: resultRow.modelData.subtitle || ""
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.surfaceVariantText
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                StyledText {
                                    id: badge
                                    anchors.right: parent.right
                                    anchors.rightMargin: Theme.spacingS
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: resultRow.modelData.badge || ""
                                    font.pixelSize: Theme.fontSizeXSmall
                                    color: Theme.surfaceVariantText
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.selectedIndex = resultRow.index
                                    onClicked: mouse => {
                                        root.selectedIndex = resultRow.index;
                                        if (mouse.button === Qt.RightButton) {
                                            var p = resultRow.mapToItem(overlayRoot, mouse.x, mouse.y);
                                            root.openContextMenu(resultRow.modelData, p.x, p.y);
                                        } else {
                                            root.activateItem(resultRow.modelData);
                                        }
                                    }
                                }
                            }
                        }

                        StyledText {
                            anchors.centerIn: parent
                            visible: root.results.length === 0
                            text: root.mode === "files"
                                ? (root.query.trim().length < 2 ? root.tr("Type to search files") : (root.fileSearching ? root.tr("Searching…") : root.tr("No results")))
                                : root.tr("No results")
                            font.pixelSize: Theme.fontSizeMedium
                            color: Theme.surfaceVariantText
                        }
                    }

                    StyledText {
                        id: footerText
                        width: parent.width
                        text: root.tr("↑↓ Navigate · Enter Open · Esc Close")
                        font.pixelSize: Theme.fontSizeXSmall
                        color: Theme.surfaceVariantText
                        horizontalAlignment: Text.AlignRight
                    }
                }
            }

            Rectangle {
                id: contextMenu
                visible: root.contextOpen || opacity > 0
                opacity: root.contextOpen ? 1 : 0
                scale: root.contextOpen ? 1 : 0.95
                transformOrigin: Item.TopLeft
                enabled: root.contextOpen
                z: 200
                x: root.contextX
                y: root.contextY
                width: 268
                height: contextMenuColumn.implicitHeight + 12
                radius: Theme.cornerRadiusM
                color: Theme.surfaceContainerHigh
                border.width: Theme.outlineWidth
                border.color: Theme.outlineVariant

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

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: mouse => mouse.accepted = true
                }

                Column {
                    id: contextMenuColumn
                    x: 6
                    y: 6
                    width: parent.width - 12
                    spacing: 0

                    Repeater {
                        model: root.contextActions

                        delegate: Rectangle {
                            id: actionRow
                            required property var modelData
                            width: contextMenuColumn.width
                            height: 40
                            radius: Theme.cornerRadiusS
                            color: actionMouse.containsMouse ? Theme.withAlpha(Theme.onSurface, 0.08) : "transparent"

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.reduceMotion ? 0 : Theme.expressiveDurations.expressiveFastEffects
                                }
                            }

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.spacingS
                                anchors.rightMargin: Theme.spacingS
                                spacing: Theme.spacingS

                                DIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: actionRow.modelData.icon || "play_arrow"
                                    size: Theme.iconSizeSmall
                                    color: actionRow.modelData.destructive ? Theme.error : Theme.onSurface
                                }

                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: actionRow.modelData.label || ""
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: actionRow.modelData.destructive ? Theme.error : Theme.onSurface
                                }
                            }

                            MouseArea {
                                id: actionMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.runContextAction(actionRow.modelData.id)
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: confirmDialog
                visible: root.pendingUninstall !== null || opacity > 0
                opacity: root.pendingUninstall !== null ? 1 : 0
                scale: root.pendingUninstall !== null ? 1 : 0.95
                transformOrigin: Item.Center
                enabled: root.pendingUninstall !== null
                z: 300
                anchors.centerIn: parent
                width: 420
                height: confirmColumn.implicitHeight + Theme.spacingL * 2
                radius: Theme.cornerRadiusL
                color: Theme.surfaceContainerHigh
                border.width: Theme.outlineWidth
                border.color: Theme.outlineVariant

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

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: mouse => mouse.accepted = true
                }

                Column {
                    id: confirmColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Theme.spacingL
                    spacing: Theme.spacingM

                    StyledText {
                        width: parent.width
                        text: root.pendingUninstall ? root.tr("Uninstall %1?", root.pendingUninstall.name || "") : ""
                        font.pixelSize: Theme.fontSizeLarge
                        font.weight: Theme.fontWeightMedium
                        color: Theme.onSurface
                        wrapMode: Text.WordWrap
                    }

                    StyledText {
                        width: parent.width
                        text: root.tr("The launcher entry, icon and installed app registration will be removed. Browser profile data is kept.")
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                        wrapMode: Text.WordWrap
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: Theme.spacingS

                        OverlayButton {
                            label: root.tr("Cancel")
                            primary: false
                            onClicked: root.pendingUninstall = null
                        }

                        OverlayButton {
                            label: root.tr("Uninstall")
                            primary: true
                            onClicked: root.confirmUninstall()
                        }
                    }
                }
            }

            FocusScope {
                anchors.fill: parent
                focus: root.launcherOpen
                Keys.onPressed: event => {
                    if (!root.launcherOpen)
                        return;
                    if (event.key === Qt.Key_Escape) {
                        root.handleEscape();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Down) {
                        root.moveSelection(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up) {
                        root.moveSelection(-1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.activateSelected();
                        event.accepted = true;
                    }
                }
            }
        }
    }

    horizontalBarPill: Component {
        Item {
            implicitWidth: launcherButtonItem.width
            implicitHeight: launcherButtonItem.height

            Rectangle {
                id: launcherButtonItem
                width: Math.max(root.iconSizeLarge + 12, 32)
                height: width
                radius: Theme.cornerRadiusS
                color: launcherButtonArea.containsMouse || root.launcherOpen
                    ? Theme.withAlpha(Theme.surfaceText, 0.10)
                    : "transparent"

                DIcon {
                    anchors.centerIn: parent
                    name: "apps"
                    size: root.iconSizeLarge
                    color: Theme.widgetIconColor
                }

                MouseArea {
                    id: launcherButtonArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleLauncher()
                }
            }
        }
    }

    verticalBarPill: horizontalBarPill
}
