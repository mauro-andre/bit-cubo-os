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

    readonly property var pages: [
        { "id": "appearance", "icon": "sun", "label": I18n.tr("settings.appearance") },
        { "id": "bar", "icon": "column", "label": I18n.tr("settings.bar") },
        { "id": "notifications", "icon": "bell", "label": I18n.tr("settings.notifications") },
        { "id": "updates", "icon": "sync", "label": I18n.tr("settings.updates") },
        { "id": "shortcuts", "icon": "keyboard", "label": I18n.tr("settings.shortcuts") },
        { "id": "about", "icon": "info", "label": I18n.tr("settings.about") }
    ]

    readonly property var shortcuts: [
        { "label": I18n.tr("shortcuts.launcher"), "keys": "Mod+Space" },
        { "label": I18n.tr("shortcuts.controlCenter"), "keys": "Mod+A" },
        { "label": I18n.tr("shortcuts.notifications"), "keys": "Mod+Ctrl+N" },
        { "label": I18n.tr("shortcuts.overview"), "keys": "Mod+O" },
        { "label": I18n.tr("shortcuts.terminal"), "keys": "Mod+T" }
    ]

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

    // Atualizações (bootc/uupd via pkexec; status/check usam regra polkit)
    property bool updatesChecking: false
    property bool updatesChecked: false
    property string updatesInstalled: "?"
    property string updatesStaged: ""
    property bool updatesStagedPresent: false
    property bool updatesAvailable: false
    property string updatesLatest: ""
    property string updatesError: ""
    property string updatesVerifyRaw: ""

    function refreshBootcStatus() {
        if (!bootcStatusProc.running)
            bootcStatusProc.running = true;
    }

    function applyBootcStatus(raw) {
        try {
            var doc = JSON.parse(String(raw || "{}"));
            var st = (doc && doc.status) || ({});
            var booted = st.booted || ({});
            var image = booted.image || ({});
            settings.updatesInstalled = String(image.version || image.imageDigest || image.digest || "?");
            var stagedImg = (st.staged && st.staged.image) ? st.staged.image : null;
            settings.updatesStagedPresent = stagedImg !== null;
            settings.updatesStaged = stagedImg ? String(stagedImg.version || stagedImg.imageDigest || stagedImg.digest || "?") : "";
        } catch (e) {
            console.warn("bitcubo-settings: bootc status inválido:", e);
        }
    }

    function checkUpdates() {
        if (bootcVerifyProc.running)
            return;
        settings.updatesChecking = true;
        settings.updatesChecked = false;
        settings.updatesError = "";
        settings.updatesAvailable = false;
        settings.updatesLatest = "";
        settings.updatesVerifyRaw = "";
        bootcVerifyProc.running = true;
    }

    function finishVerify(exitCode) {
        settings.updatesChecking = false;
        settings.updatesChecked = true;
        var raw = String(settings.updatesVerifyRaw || "");
        if (exitCode === 0) {
            var mver = raw.match(/Version:\s*([^\s]+)/);
            if (mver && mver[1].length > 0) {
                settings.updatesLatest = mver[1];
                settings.updatesAvailable = (settings.updatesLatest !== settings.updatesInstalled);
            } else {
                settings.updatesLatest = settings.updatesInstalled;
                settings.updatesAvailable = false;
            }
            return;
        }
        var errLine = "";
        var lines = raw.split(/\r?\n/);
        for (var i = 0; i < lines.length; i++) {
            var line = String(lines[i] || "").trim();
            if (line.length === 0)
                continue;
            errLine = line.replace(/^error:\s*/i, "");
            break;
        }
        settings.updatesError = errLine.length > 0 ? errLine : I18n.tr("updates.error");
    }

    Process {
        id: bootcStatusProc
        command: ["pkexec", "bootc", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: settings.applyBootcStatus(text)
        }
    }

    Process {
        id: bootcVerifyProc
        command: ["pkexec", "bootc", "upgrade", "--check"]
        stdout: SplitParser {
            onRead: function(line) {
                settings.updatesVerifyRaw += String(line) + "\n";
            }
        }
        stderr: SplitParser {
            onRead: function(line) {
                settings.updatesVerifyRaw += String(line) + "\n";
            }
        }
        onExited: function(exitCode) {
            settings.finishVerify(exitCode);
        }
    }

    Component.onCompleted: settings.refreshBootcStatus()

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

    function open(page) {
        hideTimer.stop();
        settings.opened = true;
        settings.contentShown = false;
        if (page && page.length > 0)
            settings.currentPage = page;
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
        settings.contentShown = false;
        hideTimer.restart();
    }

    function toggle() {
        if (settings.opened && settings.contentShown)
            settings.close();
        else
            settings.open();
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
        height: Math.min(570, settings.height - 100)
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

            Column {
                anchors.top: sidebarTitle.bottom
                anchors.topMargin: 14
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 4

                Repeater {
                    model: settings.pages

                    delegate: Rectangle {
                        width: parent.width
                        height: 38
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

            Text {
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

                Column {
                    id: pageColumn
                    width: pageFlick.width
                    spacing: 16

                    // ── Aparência ──────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "appearance"
                        width: parent.width
                        spacing: 18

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

                    // ── Barra e abas ───────────────────────────────────
                    Column {
                        visible: settings.currentPage === "bar"
                        width: parent.width
                        spacing: 16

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

                    // ── Notificações ───────────────────────────────────
                    Column {
                        visible: settings.currentPage === "notifications"
                        width: parent.width
                        spacing: 16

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
                            height: updatesCol.implicitHeight + 20
                            radius: Theme.radiusMd
                            color: Theme.withAlpha(Theme.bgHigh, 0.45)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.outline, 0.5)

                            Column {
                                id: updatesCol
                                x: 12
                                y: 12
                                width: parent.width - 24
                                spacing: 8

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
                                        text: settings.updatesInstalled
                                        color: Theme.textPrimary
                                        font.family: Theme.monoFamily
                                        font.pixelSize: Theme.captionStrongSize
                                        font.weight: Theme.captionStrongWeight
                                        elide: Text.ElideMiddle
                                        maximumLineCount: 1
                                    }
                                }

                                RowLayout {
                                    visible: settings.updatesStagedPresent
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
                                        text: settings.updatesStaged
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

                                Text {
                                    width: parent.width
                                    visible: text.length > 0
                                    text: {
                                        if (settings.updatesChecking)
                                            return I18n.tr("updates.checking");
                                        if (settings.updatesError.length > 0)
                                            return I18n.tr("updates.error") + ": " + settings.updatesError;
                                        if (settings.updatesChecked) {
                                            if (settings.updatesAvailable)
                                                return I18n.tr("updates.available", settings.updatesLatest);
                                            return I18n.tr("updates.latest");
                                        }
                                        if (settings.updatesStagedPresent)
                                            return I18n.tr("updates.stagedReady", settings.updatesStaged);
                                        return "";
                                    }
                                    color: settings.updatesError.length > 0
                                        ? Theme.error
                                        : (settings.updatesChecking
                                            ? Theme.textSecondary
                                            : ((settings.updatesAvailable || settings.updatesStagedPresent)
                                                ? Theme.gold
                                                : Theme.success))
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.compactStrongSize
                                    font.weight: Theme.compactStrongWeight
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }

                                RowLayout {
                                    width: parent.width
                                    spacing: 8

                                    BitButton {
                                        kind: "primary"
                                        icon: "sync"
                                        label: settings.updatesChecking
                                            ? I18n.tr("updates.checking")
                                            : I18n.tr("updates.check")
                                        buttonHeight: 32
                                        enabled: !settings.updatesChecking
                                        onClicked: settings.checkUpdates()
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

                    // ── Atalhos ────────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "shortcuts"
                        width: parent.width
                        spacing: 10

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
                            model: settings.shortcuts

                            delegate: RowLayout {
                                width: parent.width
                                height: 40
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
                                    implicitWidth: keyText.implicitWidth + 16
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

                    // ── Sobre ──────────────────────────────────────────
                    Column {
                        visible: settings.currentPage === "about"
                        width: parent.width
                        spacing: 10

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
