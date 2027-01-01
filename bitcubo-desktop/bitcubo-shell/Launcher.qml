import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../bitcubo-ui"

// Launcher/Spotlight do Bit Cubo Shell (MVP inicial):
// overlay layer-shell em tela cheia, cartão de vidro central, busca de apps
// (DesktopEntries), teclado (↑↓/Enter/Esc) e mouse. Aberto pela barra ou IPC.
PanelWindow {
    id: launcher

    property bool opened: false
    property bool contentShown: false
    property string query: ""
    property int selectedIndex: 0
    property var allApps: []
    property var nativeApps: []
    property var webApps: []
    property var results: []

    readonly property string webCli: Quickshell.env("BITCUBO_WEB_CLI") || "bitcubo-web"
    readonly property string pwaListCli: Quickshell.env("BITCUBO_PWA_LIST_CLI") || "/usr/libexec/bit-cubo/pwa-list.sh"
    readonly property string pwaOpenCli: Quickshell.env("BITCUBO_PWA_OPEN_CLI") || "/usr/libexec/bit-cubo/pwa-open.sh"

    // Menu de contexto (botão direito em um app)
    property bool menuOpen: false
    property var menuEntry: null
    property int menuIndex: -1
    property real menuX: 0
    property real menuY: 0
    readonly property int menuWidth: 228

    WlrLayershell.namespace: "bitcubo-shell-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: launcher.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: launcher.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    // Blur real do compositor (ext-background-effect-v1) atrás do cartão e do menu.
    BackgroundEffect.blurRegion: Region {
        Region {
            item: card
            radius: Theme.radiusXl
        }
        Region {
            item: launcher.menuOpen ? entryMenuSurface : null
            x: entryMenuSurface.x
            y: entryMenuSurface.y
            width: launcher.menuOpen ? entryMenuSurface.width : 0
            height: launcher.menuOpen ? entryMenuSurface.height : 0
            radius: Theme.radiusLg
        }
    }

    Component.onCompleted: launcher.loadApps()

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            launcher.loadApps();
        }
    }

    Connections {
        target: Config
        function onShowWebAppsChanged() {
            launcher.rebuildAllApps();
        }
    }

    Process {
        id: webAppsProcess
        command: [launcher.pwaListCli]
        stdout: StdioCollector {
            onStreamFinished: {
                var items = [];
                var raw = String(text || "").trim();
                if (raw.length > 0) {
                    try {
                        var parsed = JSON.parse(raw);
                        if (Array.isArray(parsed)) {
                            for (var i = 0; i < parsed.length; i++) {
                                var w = parsed[i];
                                if (w && w.name)
                                    items.push(launcher.webResult(w));
                            }
                        }
                    } catch (e) {
                        console.warn("bitcubo-launcher: pwa-list inválido:", e);
                    }
                }
                launcher.webApps = items;
                launcher.rebuildAllApps();
            }
        }
    }

    Timer {
        id: hideTimer
        interval: Math.max(60, Theme.effectiveDurFast)
        repeat: false
        onTriggered: {
            if (!launcher.contentShown)
                launcher.opened = false;
        }
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (launcher.opened) {
                searchInput.forceActiveFocus();
                searchInput.selectAll();
            }
        }
    }

    function open() {
        hideTimer.stop();
        launcher.opened = true;
        launcher.contentShown = false;
        launcher.query = "";
        searchInput.text = "";
        launcher.closeMenu();
        launcher.loadApps();
        launcher.filter();
        Qt.callLater(function() {
            if (launcher.opened) {
                launcher.contentShown = true;
                focusTimer.restart();
            }
        });
    }

    function close() {
        if (!launcher.opened)
            return;
        launcher.closeMenu();
        launcher.contentShown = false;
        hideTimer.restart();
    }

    function stripDesktopId(id) {
        return String(id || "").replace(/\.desktop$/, "");
    }

    function pinIdFor(entry) {
        if (!entry)
            return "";
        if (entry.pinId !== undefined && entry.pinId !== null && String(entry.pinId).length > 0)
            return launcher.stripDesktopId(entry.pinId);
        return launcher.stripDesktopId(entry.id || "");
    }

    function isPinned(entry) {
        var pid = launcher.pinIdFor(entry);
        return pid.length > 0 && (Config.pinIds || []).indexOf(pid) !== -1;
    }

    function togglePin(entry) {
        var pid = launcher.pinIdFor(entry);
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

    function openEntryMenu(index, entry, px, py) {
        launcher.menuIndex = index;
        launcher.menuEntry = entry;
        launcher.menuX = Math.max(8, Math.min(launcher.width - launcher.menuWidth - 8, Math.round(px)));
        launcher.menuY = Math.max(8, Math.min(launcher.height - 130, Math.round(py)));
        launcher.menuOpen = true;
    }

    function closeMenu() {
        launcher.menuOpen = false;
        launcher.menuEntry = null;
        launcher.menuIndex = -1;
    }

    function toggle() {
        if (launcher.opened && launcher.contentShown)
            launcher.close();
        else
            launcher.open();
    }

    function nativeResult(e) {
        var id = launcher.stripDesktopId(e.id || e.execString || "");
        return {
            "kind": "app",
            "id": id,
            "pinId": id,
            "name": String(e.name || id),
            "genericName": String(e.genericName || ""),
            "comment": String(e.comment || ""),
            "icon": String(e.icon || ""),
            "iconSource": "",
            "entry": e,
            "webApp": null,
            "actions": (e.actions && typeof e.actions.length === "number") ? e.actions : []
        };
    }

    function webResult(w) {
        var id = String(w.desktop_id || w.id || w.slug || w.name || "");
        var pid = String(w.desktop_id || w.id || w.slug || w.wm_class || w.name || "");
        return {
            "kind": "web",
            "id": id,
            "pinId": pid,
            "name": String(w.name || id),
            "genericName": I18n.tr("launcher.webApp"),
            "comment": String(w.url || ""),
            "icon": "",
            "iconSource": String(w.icon || ""),
            "entry": null,
            "webApp": w,
            "actions": []
        };
    }

    function isWebDesktopId(id) {
        var s = String(id || "");
        if (s.indexOf("chrome-") === 0 || s.indexOf("bitcubo-web-app-") === 0)
            return true;
        var webs = launcher.webApps || [];
        for (var i = 0; i < webs.length; i++) {
            var w = webs[i] ? webs[i].webApp : null;
            if (!w)
                continue;
            if (String(w.desktop_id || "") === s || String(w.id || "") === s || String(w.wm_class || "") === s)
                return true;
        }
        return false;
    }

    function rebuildAllApps() {
        var natives = (launcher.nativeApps || []).filter(function(item) {
            return !launcher.isWebDesktopId(item.id);
        });
        var webs = Config.showWebApps ? (launcher.webApps || []) : [];
        var all = natives.concat(webs);
        all.sort(function(a, b) {
            return String(a.name || "").toLowerCase().localeCompare(String(b.name || "").toLowerCase());
        });
        launcher.allApps = all;
        launcher.filter();
    }

    function refreshWebApps() {
        if (!webAppsProcess.running)
            webAppsProcess.running = true;
    }

    function loadApps() {
        var source = (typeof DesktopEntries !== "undefined" && DesktopEntries.applications)
            ? (DesktopEntries.applications.values || [])
            : [];
        var out = [];
        for (var i = 0; i < source.length; i++) {
            var e = source[i];
            if (!e || e.noDisplay === true)
                continue;
            if (String(e.name || "").trim().length === 0)
                continue;
            out.push(launcher.nativeResult(e));
        }
        launcher.nativeApps = out;
        launcher.rebuildAllApps();
        launcher.refreshWebApps();
    }

    function iconSourceFor(item) {
        if (!item)
            return "";
        if (item.iconSource && String(item.iconSource).length > 0) {
            var s = String(item.iconSource);
            if (s.indexOf("image://") === 0 || s.indexOf("file://") === 0 || s.indexOf("qrc:") === 0)
                return s;
            if (s.charAt(0) === "/")
                return "file://" + s;
            try {
                var p0 = Quickshell.iconPath(s, true);
                if (p0 && p0.length > 0)
                    return p0;
            } catch (err0) {}
            return s;
        }
        var icon = item.icon && String(item.icon).length > 0 ? String(item.icon) : String(item.id || "");
        if (icon.length === 0)
            return "";
        try {
            return Quickshell.iconPath(icon, true);
        } catch (err) {
            return "";
        }
    }

    function filter() {
        var q = String(launcher.query || "").trim().toLowerCase();
        var out = [];
        if (q.length === 0) {
            out = launcher.allApps.slice(0, 80);
        } else {
            var prefix = [];
            var contains = [];
            for (var i = 0; i < launcher.allApps.length; i++) {
                var e = launcher.allApps[i];
                var name = String(e.name || "").toLowerCase();
                var hay = name + " " + String(e.genericName || "").toLowerCase()
                    + " " + String(e.comment || "").toLowerCase() + " " + String(e.id || "").toLowerCase();
                if (name.indexOf(q) === 0) {
                    prefix.push(e);
                } else if (hay.indexOf(q) !== -1) {
                    contains.push(e);
                }
            }
            out = prefix.concat(contains).slice(0, 80);
        }
        launcher.results = out;
        launcher.selectedIndex = out.length > 0 ? 0 : -1;
        if (resultsView)
            resultsView.positionViewAtBeginning();
    }

    function moveSelection(delta) {
        if (launcher.results.length === 0)
            return;
        var next = launcher.selectedIndex + delta;
        if (next < 0)
            next = launcher.results.length - 1;
        if (next >= launcher.results.length)
            next = 0;
        launcher.selectedIndex = next;
        resultsView.positionViewAtIndex(next, ListView.Contain);
    }

    function activateIndex(idx) {
        if (!launcher.opened || !launcher.contentShown)
            return;
        if (idx < 0 || idx >= launcher.results.length)
            return;
        var item = launcher.results[idx];
        if (!item)
            return;
        launcher.close();
        if (item.kind === "web" && item.webApp) {
            var app = item.webApp;
            if (app.source === "bitcubo-web" && app.slug)
                Quickshell.execDetached([launcher.webCli, "app", String(app.slug)]);
            else
                Quickshell.execDetached([launcher.pwaOpenCli, String(app.desktop_id || app.id)]);
            return;
        }
        launcher.executeNativeEntry(item);
    }

    function executeNativeEntry(item) {
        var entry = item ? item.entry : null;
        if (!entry)
            return;
        try {
            if (typeof entry.execute === "function") {
                entry.execute();
                return;
            }
        } catch (e) {}
        try {
            if (entry.command && entry.command.length > 0) {
                Quickshell.execDetached(entry.command);
                return;
            }
        } catch (e2) {}
        Quickshell.execDetached(["gtk-launch", String(entry.id || "")]);
    }

    function openNewWindow(entry) {
        if (!entry)
            return;
        if (entry.kind === "web" && entry.webApp) {
            var app = entry.webApp;
            var desk = String(app.desktop_id || app.id || "");
            if (desk.length > 0)
                Quickshell.execDetached([launcher.pwaOpenCli, "--new", desk]);
            else if (app.slug)
                Quickshell.execDetached([launcher.webCli, "app", String(app.slug)]);
            return;
        }
        launcher.executeNativeEntry(entry);
    }

    function activateSelected() {
        launcher.activateIndex(launcher.selectedIndex);
    }

    // ── Scrim + cartão ──────────────────────────────────────────────────

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: launcher.contentShown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: launcher.close()
        }
    }

    Item {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.14)
        width: Math.min(640, parent.width - 80)
        height: Math.min(520, Math.max(190,
            55 + Math.min(360, Math.max(64, launcher.results.length * 50 + 12)) + 36))
        opacity: launcher.contentShown ? 1 : 0
        scale: launcher.contentShown ? 1 : 0.97
        transformOrigin: Item.Top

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

        // impede que cliques no cartão fechem pelo scrim
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        GlassSurface {
            anchors.fill: parent
            glassRadius: Theme.radiusXl
            tint: Theme.glassPopup
        }

        Column {
            anchors.fill: parent
            spacing: 0
            z: 1

            // Campo de busca
            Item {
                width: parent.width
                height: 55

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    BitIcon {
                        name: "search"
                        size: 20
                        color: searchInput.text.length > 0 ? Theme.accent : Theme.textSecondary
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        TextInput {
                            id: searchInput
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.textPrimary
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentOn
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.subtitleSize
                            font.weight: Theme.subtitleWeight
                            clip: true
                            focus: true
                            onTextChanged: {
                                if (launcher.menuOpen)
                                    launcher.closeMenu();
                                if (launcher.query !== text) {
                                    launcher.query = text;
                                    launcher.filter();
                                }
                            }
                            onAccepted: launcher.activateSelected()
                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Escape) {
                                    if (launcher.menuOpen)
                                        launcher.closeMenu();
                                    else
                                        launcher.close();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Down) {
                                    launcher.moveSelection(1);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up) {
                                    launcher.moveSelection(-1);
                                    event.accepted = true;
                                }
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text.length === 0
                            text: I18n.tr("launcher.placeholder")
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.subtitleSize
                            font.weight: Theme.weightRegular
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Theme.separator
                }
            }

            // Lista de resultados
            Item {
                width: parent.width
                height: parent.height - 55 - 36

                ListView {
                    id: resultsView
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    model: launcher.results
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    KineticScroll { flickable: resultsView }

                    delegate: Rectangle {
                        id: row
                        width: resultsView.width
                        height: 48
                        radius: Theme.radiusSm
                        color: index === launcher.selectedIndex
                            ? Theme.accentContainer
                            : (rowMouse.containsMouse ? Theme.hoverBg : "transparent")
                        border.width: index === launcher.selectedIndex ? 1 : 0
                        border.color: Theme.tabActiveBorder

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.effectiveDurFast
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.curveStandard
                            }
                        }

                        readonly property string iconSrc: launcher.iconSourceFor(modelData)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 12
                            spacing: 12

                            Item {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                Layout.alignment: Qt.AlignVCenter

                                Image {
                                    id: appIconImg
                                    anchors.fill: parent
                                    source: row.iconSrc
                                    sourceSize.width: 48
                                    sourceSize.height: 48
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    visible: row.iconSrc.length > 0 && status === Image.Ready
                                }

                                BitIcon {
                                    anchors.centerIn: parent
                                    visible: !appIconImg.visible
                                    name: modelData && modelData.kind === "web" ? "globe" : "window"
                                    size: 20
                                    color: index === launcher.selectedIndex ? Theme.accentContainerText : Theme.textSecondary
                                }
                            }

                            Column {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 1

                                Text {
                                    width: parent.width
                                    text: modelData ? String(modelData.name || "") : ""
                                    color: index === launcher.selectedIndex ? Theme.accentContainerText : Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.bodyStrongSize
                                    font.weight: index === launcher.selectedIndex ? Theme.bodyStrongWeight : Theme.weightRegular
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    wrapMode: Text.NoWrap
                                }

                                Text {
                                    width: parent.width
                                    visible: text.length > 0
                                    text: {
                                        if (!modelData)
                                            return "";
                                        var g = String(modelData.genericName || "").trim();
                                        var c = String(modelData.comment || "").trim();
                                        return g.length > 0 ? g : c;
                                    }
                                    color: index === launcher.selectedIndex
                                        ? Theme.withAlpha(Theme.accentContainerText, 0.78)
                                        : Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.captionSize
                                    font.weight: Theme.captionWeight
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    wrapMode: Text.NoWrap
                                }
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    var p = mapToItem(null, mouse.x, mouse.y);
                                    launcher.openEntryMenu(index, modelData, p.x + 4, p.y + 4);
                                } else {
                                    launcher.activateIndex(index);
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: launcher.results.length === 0
                    text: I18n.tr("launcher.empty")
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.bodySize
                    font.weight: Theme.bodyWeight
                }
            }

            // Rodapé com dicas
            Rectangle {
                width: parent.width
                height: 36
                color: "transparent"

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: Theme.separator
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("launcher.hint")
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.captionSize
                    font.weight: Theme.captionWeight
                }
            }
        }
    }
    // ── Menu de contexto do app (botão direito) ─────────────────────────

    Item {
        id: entryMenuLayer
        anchors.fill: parent
        z: 30
        enabled: launcher.menuOpen
        opacity: launcher.menuOpen ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveStandard
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: launcher.menuOpen
            onClicked: launcher.closeMenu()
        }

        GlassSurface {
            id: entryMenuSurface
            x: launcher.menuX
            y: launcher.menuY
            width: launcher.menuWidth
            height: entryMenuColumn.implicitHeight + 10
            glassRadius: Theme.radiusLg
            tint: Theme.glassPopup
            scale: launcher.menuOpen ? 1 : 0.96

            Behavior on scale {
                NumberAnimation {
                    duration: Theme.effectiveDurFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curveStandard
                }
            }

            Column {
                id: entryMenuColumn
                x: 5
                y: 5
                width: parent.width - 10

                // Cabeçalho com ícone + nome do app
                Item {
                    width: entryMenuColumn.width
                    height: 32

                    Item {
                        id: entryMenuIconBox
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        readonly property string iconSrc: launcher.iconSourceFor(launcher.menuEntry)

                        Image {
                            id: entryMenuIcon
                            anchors.fill: parent
                            source: entryMenuIconBox.iconSrc
                            sourceSize.width: 36
                            sourceSize.height: 36
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            visible: entryMenuIconBox.iconSrc.length > 0 && status === Image.Ready
                        }

                        BitIcon {
                            anchors.centerIn: parent
                            visible: !entryMenuIcon.visible
                            name: launcher.menuEntry && launcher.menuEntry.kind === "web" ? "globe" : "window"
                            size: 16
                            color: Theme.textSecondary
                        }
                    }

                    Text {
                        anchors.left: entryMenuIconBox.right
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: launcher.menuEntry ? String(launcher.menuEntry.name || "") : ""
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
                    width: entryMenuColumn.width
                    height: 1
                    color: Theme.separator
                    opacity: 0.9
                }

                BitMenuItem {
                    width: entryMenuColumn.width
                    icon: "expand"
                    label: I18n.tr("actions.openApp")
                    onClicked: {
                        var idx = launcher.menuIndex;
                        launcher.closeMenu();
                        launcher.activateIndex(idx);
                    }
                }

                BitMenuItem {
                    width: entryMenuColumn.width
                    visible: launcher.menuEntry && launcher.menuEntry.kind === "web"
                    icon: "window-new"
                    label: I18n.tr("actions.openNewWindow")
                    onClicked: {
                        var entry = launcher.menuEntry;
                        launcher.closeMenu();
                        launcher.openNewWindow(entry);
                    }
                }

                BitMenuItem {
                    width: entryMenuColumn.width
                    icon: launcher.isPinned(launcher.menuEntry) ? "pin-off" : "pin"
                    label: launcher.isPinned(launcher.menuEntry) ? I18n.tr("actions.unpinFromBar") : I18n.tr("actions.pinToBar")
                    onClicked: {
                        var entry = launcher.menuEntry;
                        launcher.closeMenu();
                        launcher.togglePin(entry);
                    }
                }

                // Ações extras declaradas pelo app (.desktop Actions=...)
                Rectangle {
                    visible: launcher.menuEntry && launcher.menuEntry.actions
                        && launcher.menuEntry.actions.length > 0
                    width: entryMenuColumn.width
                    height: visible ? 1 : 0
                    color: Theme.separator
                    opacity: 0.9
                }

                Repeater {
                    model: launcher.menuEntry && launcher.menuEntry.actions
                        ? launcher.menuEntry.actions
                        : []

                    delegate: BitMenuItem {
                        width: entryMenuColumn.width
                        icon: "window"
                        iconSource: modelData && modelData.icon
                            ? Quickshell.iconPath(String(modelData.icon), true)
                            : ""
                        label: modelData ? String(modelData.name || "") : ""
                        onClicked: {
                            var action = modelData;
                            launcher.closeMenu();
                            try {
                                if (action && typeof action.execute === "function")
                                    action.execute();
                            } catch (e) {}
                        }
                    }
                }
            }
        }
    }

}
