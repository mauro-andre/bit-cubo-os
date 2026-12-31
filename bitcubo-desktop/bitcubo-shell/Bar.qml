import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// Barra do Bit Cubo Shell (v0.2):
// vidro Lucid (blur via niri layer-rule no namespace bitcubo-shell-bar),
// launcher, workspace dots, pins, abas = colunas do workspace ativo do niri,
// ciclo de 3 modos, ações inline, botão + e relógio/data.
PanelWindow {
    id: bar

    property var niri: null
    property var now: new Date()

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
    readonly property var pins: [
        { "id": "dev.duxlabs.files", "icon": "system-file-manager", "name": "Files" },
        { "id": "kitty", "icon": "kitty", "name": "Kitty" },
        { "id": "bitcubo-web", "icon": "bitcubo-web", "name": "Bit Cubo Web" }
    ]

    readonly property string dateText: {
        var s = Qt.formatDateTime(bar.now, "ddd, dd MMM");
        return s.length > 0 ? s.charAt(0).toUpperCase() + s.slice(1) : s;
    }

    readonly property bool showDots: (niri ? niri.workspaceDots.length : 0) > 1
    readonly property var columns: niri ? niri.activeColumns : []

    onColumnsChanged: Qt.callLater(bar.revealFocusedTab)

    function revealFocusedTab() {
        for (var i = 0; i < tabsView.count; i++) {
            var item = tabsView.itemAtIndex(i);
            if (item && item.col && item.col.focused) {
                tabsView.positionViewAtIndex(i, ListView.Contain);
                break;
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: bar.now = new Date()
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
        for (var i = 0; i < bar.pins.length; i++) {
            if (bar.pins[i].id === appId)
                return bar.pins[i].name || appId;
        }
        return String(appId || "?");
    }

    function appIconSource(appId) {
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
        for (var i = 0; i < bar.pins.length; i++) {
            if (bar.pins[i].id === appId && bar.pins[i].icon) {
                try {
                    var p3 = Quickshell.iconPath(String(bar.pins[i].icon), true);
                    if (p3 && p3.length > 0)
                        return p3;
                } catch (e2) {}
            }
        }
        return "";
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

    function activatePin(pin) {
        var w = bar.windowForApp(pin.id);
        if (w && bar.niri) {
            bar.niri.focusWindow(w.id);
            return;
        }
        bar.launchApp(pin.id);
    }

    function openLauncher() {
        Quickshell.execDetached([Quickshell.env("BITCUBO_LAUNCHER_CLI") || "bitcubo-launcher"]);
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

    component WorkspaceDots: Row {
        spacing: 2
        visible: bar.showDots

        Repeater {
            model: bar.niri ? bar.niri.workspaceDots : []
            delegate: Item {
                width: 20
                height: 30

                Rectangle {
                    anchors.centerIn: parent
                    width: modelData.active ? 18 : 6
                    height: 6
                    radius: 3
                    color: modelData.active ? Theme.accent : Theme.textSecondary
                    opacity: modelData.active ? 1.0 : (dotMouse.containsMouse ? 0.8 : 0.38)

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.effectiveDurBase
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.curveStandard
                        }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Theme.effectiveDurFast }
                    }
                }

                Rectangle {
                    visible: modelData.urgent === true
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    radius: 7
                    color: Theme.withAlpha(Theme.gold, 0.18)
                    border.width: 1
                    border.color: Theme.withAlpha(Theme.gold, 0.55)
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

    component PinStrip: Row {
        spacing: 2

        Repeater {
            model: bar.pins
            delegate: Item {
                id: pin

                readonly property var win: bar.windowForApp(modelData.id)
                readonly property string label: bar.appDisplayName(modelData.id)
                readonly property string iconSrc: bar.appIconSource(modelData.id)
                readonly property string fallback: label.length > 0 ? label.charAt(0).toUpperCase() : "?"

                width: 30
                height: 30

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusSm
                    color: pinMouse.containsMouse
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
                    sourceSize.width: 36
                    sourceSize.height: 36
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    visible: pin.iconSrc.length > 0 && status === Image.Ready
                }

                Rectangle {
                    visible: !pinImg.visible
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    radius: 6
                    color: pin.win && pin.win.is_focused ? Theme.accentContainer : Theme.bgHighest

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
                }

                MouseArea {
                    id: pinMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    onClicked: function(event) {
                        if (event.button === Qt.MiddleButton)
                            bar.launchApp(modelData.id);
                        else
                            bar.activatePin(modelData);
                    }
                }
            }
        }
    }

    component ClockPill: Rectangle {
        id: clock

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

        property var col: modelData
        readonly property var colState: col.state || ({})
        readonly property string iconSrc: bar.appIconSource(col.appId)
        readonly property string title: {
            var t = String(col.title || "");
            if (t.length > 0)
                return t;
            return bar.appDisplayName(col.appId);
        }
        readonly property string fallback: {
            var n = bar.appDisplayName(col.appId);
            return n.length > 0 ? n.charAt(0).toUpperCase() : "?";
        }
        readonly property real titleWidth: {
            var w = titleMetrics.advanceWidth(title);
            return Math.min(Theme.tabTitleMaxWidth, Math.max(12, w + 2));
        }
        readonly property real actionsWidth: Theme.tabActionPx * 2 + Theme.tabActionGap
        readonly property bool showActions: col.focused
        readonly property string cycleIcon: {
            if (col.floating)
                return "maximize";
            if (col.mode === "max")
                return "restore";
            if (col.mode === "wide")
                return "maximize";
            return "expand";
        }
        readonly property string cycleLabel: {
            if (col.floating)
                return "Maximize app";
            if (col.mode === "max")
                return "Restore app";
            if (col.mode === "wide")
                return "Maximize app";
            return "Expand column to " + String(Theme.wideColumnPercent) + "%";
        }

        FontMetrics {
            id: titleMetrics
            font.family: Theme.fontFamily
            font.pixelSize: Theme.compactStrongSize
            font.weight: col.focused ? Theme.compactStrongWeight : Theme.compactWeight
        }

        // Aba focada cresce para mostrar as ações; inativas ficam compactas.
        width: Math.max(col.focused ? 104 : 58, Math.min(Theme.tabMaxWidth,
            8 + Theme.tabIconPx + 6 + titleWidth + 8
            + (col.focused ? 6 + actionsWidth + 4 : 0)))
        height: Theme.tabHeight
        radius: Theme.tabRadius
        color: col.focused
            ? Theme.tabActiveBg
            : (tabMouse.containsMouse ? Theme.hoverBg : "transparent")
        border.width: col.focused ? 1 : 0
        border.color: Theme.tabActiveBorder
        opacity: col.focused ? 1.0 : 0.94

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
        Behavior on opacity {
            NumberAnimation { duration: Theme.effectiveDurFast }
        }

        // Ícone do app + contagem de janelas na coluna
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
                sourceSize.width: 32
                sourceSize.height: 32
                fillMode: Image.PreserveAspectFit
                smooth: true
                visible: tab.iconSrc.length > 0 && status === Image.Ready
            }

            Rectangle {
                anchors.fill: parent
                visible: !tabIconImg.visible
                radius: 5
                color: tab.col.focused ? Theme.accentContainer : Theme.bgHighest

                Text {
                    anchors.centerIn: parent
                    text: tab.fallback
                    color: tab.col.focused ? Theme.accentContainerText : Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Theme.captionStrongWeight
                }
            }

            Rectangle {
                visible: tab.col.count > 1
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

                Text {
                    anchors.centerIn: parent
                    text: tab.col.count > 9 ? "9+" : String(tab.col.count)
                    color: Theme.accentOn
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
            anchors.right: tab.col.focused ? tabActions.left : parent.right
            anchors.rightMargin: tab.col.focused ? 6 : 8
            anchors.verticalCenter: parent.verticalCenter
            text: tab.title
            color: tab.col.focused ? Theme.accentContainerText : Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.compactStrongSize
            font.weight: tab.col.focused ? Theme.compactStrongWeight : Theme.compactWeight
            elide: Text.ElideRight
            maximumLineCount: 1
            wrapMode: Text.NoWrap
        }

        // Ações inline (ciclo de 3 modos + fechar), só no hover/foco
        Row {
            id: tabActions
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.tabActionGap
            z: 2
            opacity: tab.showActions ? 1.0 : 0.0
            enabled: tab.showActions
            scale: tab.showActions ? 1.0 : 0.92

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
                iconColor: tab.col.focused ? Theme.accentContainerText : Theme.textSecondary
                hoverIconColor: tab.col.focused ? Theme.accentContainerText : Theme.textPrimary
                accessibleName: tab.cycleLabel
                onClicked: bar.niri.cycleColumn(tab.col)
            }

            IconButton {
                icon: "close"
                iconSize: 12
                buttonSize: Theme.tabActionPx
                showBackground: true
                destructive: true
                iconColor: tab.col.focused ? Theme.accentContainerText : Theme.textSecondary
                hoverIconColor: Theme.error
                accessibleName: "Close"
                onClicked: bar.niri.closeWindow(tab.col.activeWindowId)
            }
        }

        // Indicador discreto da aba ativa
        Rectangle {
            visible: tab.col.focused
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            width: Math.min(26, Math.max(14, tab.width * 0.2))
            height: 2
            radius: 1
            color: Theme.accent
            opacity: 0.9
            z: 2
        }

        MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function(event) {
                if (event.button === Qt.MiddleButton) {
                    bar.niri.closeWindow(tab.col.activeWindowId);
                    return;
                }
                bar.niri.focusWindow(tab.col.activeWindowId);
            }
        }
    }

    // ── Fundo de vidro full-width ───────────────────────────────────────

    Rectangle {
        anchors.fill: parent
        color: Theme.barTint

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
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 6

        IconButton {
            icon: "apps"
            iconSize: 18
            buttonSize: 30
            iconColor: Theme.textSecondary
            hoverIconColor: Theme.textPrimary
            accessibleName: "Launcher"
            onClicked: bar.openLauncher()
        }

        WorkspaceDots {
            Layout.alignment: Qt.AlignVCenter
        }

        BarSeparator { visible: bar.showDots }

        PinStrip {
            Layout.alignment: Qt.AlignVCenter
        }

        BarSeparator { visible: bar.pins.length > 0 }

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
                    model: bar.columns

                    delegate: TabItem {}

                    onCountChanged: Qt.callLater(bar.revealFocusedTab)

                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.Touchpad
                        onWheel: function(event) {
                            var maxX = Math.max(0, tabsView.contentWidth - tabsView.width);
                            var delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                            tabsView.contentX = Math.max(0, Math.min(maxX, tabsView.contentX - delta * 0.6));
                            event.accepted = true;
                        }
                    }
                }

                IconButton {
                    id: addButton
                    icon: "add"
                    iconSize: 17
                    buttonSize: 30
                    iconColor: Theme.textSecondary
                    hoverIconColor: Theme.textPrimary
                    accessibleName: "New tab"
                    onClicked: bar.openNewTab()
                }
            }
        }

        ClockPill {
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
