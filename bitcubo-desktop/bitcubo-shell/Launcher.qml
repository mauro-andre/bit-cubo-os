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
    property var results: []

    WlrLayershell.namespace: "bitcubo-shell-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: launcher.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: launcher.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    Component.onCompleted: launcher.loadApps()

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            launcher.loadApps();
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
        launcher.contentShown = false;
        hideTimer.restart();
    }

    function toggle() {
        if (launcher.opened && launcher.contentShown)
            launcher.close();
        else
            launcher.open();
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
            var name = String(e.name || "").trim();
            if (name.length === 0)
                continue;
            out.push(e);
        }
        out.sort(function(a, b) {
            return String(a.name || "").toLowerCase().localeCompare(String(b.name || "").toLowerCase());
        });
        launcher.allApps = out;
        launcher.filter();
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
        var entry = launcher.results[idx];
        if (!entry)
            return;
        launcher.close();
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
                                if (launcher.query !== text) {
                                    launcher.query = text;
                                    launcher.filter();
                                }
                            }
                            onAccepted: launcher.activateSelected()
                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Escape) {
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

                        readonly property string iconSrc: {
                            var e = modelData;
                            if (!e)
                                return "";
                            var icon = e.icon && String(e.icon).length > 0 ? String(e.icon) : String(e.id || "");
                            try {
                                return Quickshell.iconPath(icon, true);
                            } catch (err) {
                                return "";
                            }
                        }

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
                                    name: "window"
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
                            onClicked: launcher.activateIndex(index)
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
}
