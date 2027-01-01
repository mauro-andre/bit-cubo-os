import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../bitcubo-ui"

// Histórico da área de transferência (cliphist) em overlay de vidro.
// Modal como o launcher: scrim + foco de teclado exclusivo; Enter copia de
// volta pro clipboard via wl-copy, Delete remove a entrada, Esc fecha.
PanelWindow {
    id: clipboard

    property bool opened: false
    property bool contentShown: false
    property string query: ""
    property int selectedIndex: 0
    property var entries: []
    property var results: []
    property bool loading: false

    readonly property int maxResults: 120

    WlrLayershell.namespace: "bitcubo-shell-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: clipboard.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: clipboard.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    BackgroundEffect.blurRegion: Region {
        item: card
        radius: Theme.radiusXl
    }

    Process {
        id: listProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: clipboard.parseEntries(String(text || ""))
        }
        onExited: function(exitCode) {
            clipboard.loading = false;
        }
    }

    Timer {
        id: hideTimer
        interval: Math.max(60, Theme.effectiveDurFast)
        repeat: false
        onTriggered: {
            if (!clipboard.contentShown)
                clipboard.opened = false;
        }
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (clipboard.opened) {
                searchInput.forceActiveFocus();
                searchInput.selectAll();
            }
        }
    }

    function parseEntries(text) {
        var lines = String(text || "").split("\n");
        var out = [];
        for (var i = 0; i < lines.length; i++) {
            var line = String(lines[i] || "");
            if (line.length === 0)
                continue;
            var tab = line.indexOf("\t");
            var id = tab >= 0 ? line.substring(0, tab) : line;
            var preview = tab >= 0 ? line.substring(tab + 1) : "";
            if (!/^\d+$/.test(id))
                continue;
            var isImage = preview.indexOf("[[ binary data") !== -1
                || preview.indexOf("binary data") !== -1;
            out.push({
                "id": id,
                "preview": preview.length > 0 ? preview : I18n.tr("clipboard.image"),
                "isImage": isImage
            });
            if (out.length >= clipboard.maxResults)
                break;
        }
        clipboard.entries = out;
        clipboard.loading = false;
        clipboard.filter();
    }

    function filter() {
        var q = String(clipboard.query || "").trim().toLowerCase();
        var out = [];
        var src = clipboard.entries || [];
        for (var i = 0; i < src.length; i++) {
            var e = src[i];
            if (!e)
                continue;
            if (q.length === 0 || String(e.preview || "").toLowerCase().indexOf(q) !== -1)
                out.push(e);
        }
        clipboard.results = out;
        clipboard.selectedIndex = out.length > 0 ? 0 : -1;
        if (resultsView)
            resultsView.positionViewAtBeginning();
    }

    function loadEntries() {
        if (listProc.running)
            return;
        clipboard.loading = true;
        listProc.running = true;
    }

    function open() {
        hideTimer.stop();
        clipboard.opened = true;
        clipboard.contentShown = false;
        clipboard.query = "";
        searchInput.text = "";
        clipboard.selectedIndex = 0;
        clipboard.filter();
        clipboard.loadEntries();
        Qt.callLater(function() {
            if (clipboard.opened) {
                clipboard.contentShown = true;
                focusTimer.restart();
            }
        });
    }

    function close() {
        if (!clipboard.opened)
            return;
        clipboard.contentShown = false;
        hideTimer.restart();
    }

    function toggle() {
        if (clipboard.opened && clipboard.contentShown)
            clipboard.close();
        else
            clipboard.open();
    }

    function moveSelection(delta) {
        if (clipboard.results.length === 0)
            return;
        var next = clipboard.selectedIndex + delta;
        if (next < 0)
            next = clipboard.results.length - 1;
        if (next >= clipboard.results.length)
            next = 0;
        clipboard.selectedIndex = next;
        resultsView.positionViewAtIndex(next, ListView.Contain);
    }

    function copyIndex(idx) {
        if (idx < 0 || idx >= clipboard.results.length)
            return;
        var item = clipboard.results[idx];
        if (!item || !/^\d+$/.test(String(item.id)))
            return;
        clipboard.close();
        Quickshell.execDetached([
            "sh", "-c",
            "cliphist decode \"$1\" | wl-copy",
            "sh", String(item.id)
        ]);
    }

    function copySelected() {
        clipboard.copyIndex(clipboard.selectedIndex);
    }

    function deleteIndex(idx) {
        if (idx < 0 || idx >= clipboard.results.length)
            return;
        var item = clipboard.results[idx];
        if (!item || !/^\d+$/.test(String(item.id)))
            return;
        var id = String(item.id);
        Quickshell.execDetached([
            "sh", "-c",
            "printf '%s\\n' \"$1\" | cliphist delete",
            "sh", id
        ]);
        var remaining = [];
        var current = clipboard.entries || [];
        for (var i = 0; i < current.length; i++) {
            if (current[i] && String(current[i].id) !== id)
                remaining.push(current[i]);
        }
        clipboard.entries = remaining;
        clipboard.filter();
        if (clipboard.results.length > 0)
            clipboard.selectedIndex = Math.min(idx, clipboard.results.length - 1);
    }

    function deleteSelected() {
        clipboard.deleteIndex(clipboard.selectedIndex);
    }

    function clearAll() {
        Quickshell.execDetached(["sh", "-c", "cliphist wipe"]);
        clipboard.entries = [];
        clipboard.results = [];
        clipboard.selectedIndex = -1;
    }

    // ── Scrim + cartão ──────────────────────────────────────────────────

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: clipboard.contentShown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: clipboard.close()
        }
    }

    Item {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.14)
        width: Math.min(660, parent.width - 80)
        height: Math.min(540, Math.max(210,
            56 + Math.min(360, Math.max(64, clipboard.results.length * 54 + 12)) + 42))
        opacity: clipboard.contentShown ? 1 : 0
        scale: clipboard.contentShown ? 1 : 0.97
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

            // Busca
            Item {
                width: parent.width
                height: 56

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    BitIcon {
                        name: "clipboard"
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
                                if (clipboard.query !== text) {
                                    clipboard.query = text;
                                    clipboard.filter();
                                }
                            }
                            onAccepted: clipboard.copySelected()
                            Keys.onPressed: function(event) {
                                if (event.key === Qt.Key_Escape) {
                                    clipboard.close();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Down) {
                                    clipboard.moveSelection(1);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up) {
                                    clipboard.moveSelection(-1);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Delete) {
                                    clipboard.deleteSelected();
                                    event.accepted = true;
                                }
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text.length === 0
                            text: I18n.tr("clipboard.search")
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

            // Lista
            Item {
                width: parent.width
                height: parent.height - 56 - 42

                ListView {
                    id: resultsView
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    model: clipboard.results
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    KineticScroll { flickable: resultsView }

                    delegate: Rectangle {
                        id: row
                        width: resultsView.width
                        height: 54
                        radius: Theme.radiusSm
                        color: index === clipboard.selectedIndex
                            ? Theme.accentContainer
                            : (rowMouse.containsMouse ? Theme.hoverBg : "transparent")
                        border.width: index === clipboard.selectedIndex ? 1 : 0
                        border.color: Theme.tabActiveBorder

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.effectiveDurFast
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.curveStandard
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                Layout.alignment: Qt.AlignVCenter
                                radius: 7
                                color: index === clipboard.selectedIndex
                                    ? Theme.withAlpha(Theme.accentContainerText, 0.12)
                                    : Theme.withAlpha(Theme.textSecondary, 0.10)

                                BitIcon {
                                    anchors.centerIn: parent
                                    name: modelData && modelData.isImage ? "image" : "clipboard"
                                    size: 16
                                    color: index === clipboard.selectedIndex
                                        ? Theme.accentContainerText
                                        : Theme.textPrimary
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: modelData ? String(modelData.preview || "") : ""
                                color: index === clipboard.selectedIndex
                                    ? Theme.accentContainerText
                                    : Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.compactSize
                                font.weight: index === clipboard.selectedIndex
                                    ? Theme.compactStrongWeight
                                    : Theme.compactWeight
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                            }

                            IconButton {
                                visible: index === clipboard.selectedIndex || rowMouse.containsMouse
                                icon: "delete"
                                iconSize: 14
                                buttonSize: 24
                                accessibleName: I18n.tr("clipboard.remove")
                                onClicked: clipboard.deleteIndex(index)
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            z: -1
                            onClicked: clipboard.copyIndex(index)
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    visible: clipboard.results.length === 0
                    text: clipboard.loading
                        ? I18n.tr("clipboard.loading")
                        : ((clipboard.entries.length === 0)
                            ? I18n.tr("clipboard.empty")
                            : I18n.tr("clipboard.noResults"))
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.bodySize
                    font.weight: Theme.bodyWeight
                    wrapMode: Text.WordWrap
                }
            }

            // Rodapé
            Rectangle {
                width: parent.width
                height: 42
                color: "transparent"

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Theme.separator
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: I18n.tr("clipboard.hint")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        font.weight: Theme.captionWeight
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        text: I18n.tr("clipboard.itemCount", clipboard.results.length)
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.captionSize
                        font.weight: Theme.captionWeight
                    }

                    BitButton {
                        kind: "outline"
                        icon: "delete"
                        label: I18n.tr("clipboard.clearAll")
                        buttonHeight: 28
                        enabled: clipboard.entries.length > 0
                        onClicked: clipboard.clearAll()
                    }
                }
            }
        }
    }
}
