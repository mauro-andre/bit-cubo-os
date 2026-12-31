import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
    id: bar

    property var theme: null
    property var niri: null

    WlrLayershell.namespace: "bitcubo-shell-bar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true }
    margins { top: 0; left: 0; right: 0 }
    implicitHeight: theme ? theme.barHeight : 40
    exclusiveZone: implicitHeight
    color: "transparent"
    focusable: false

    readonly property var pins: [
        { "id": "dev.duxlabs.files", "icon": "system-file-manager" },
        { "id": "kitty", "icon": "kitty" },
        { "id": "bitcubo-web", "icon": "bitcubo-web" }
    ]

    function appEntry(appId) {
        try {
            if (typeof DesktopEntries !== "undefined" && DesktopEntries.heuristicLookup)
                return DesktopEntries.heuristicLookup(String(appId || ""));
        } catch (e) {}
        return null;
    }

    function appDisplayName(appId) {
        var e = appEntry(appId);
        var n = e && e.name ? String(e.name) : "";
        return n.length > 0 ? n : String(appId || "?");
    }

    function appIconSource(appId, fallbackIcon) {
        try {
            var e = appEntry(appId);
            var icon = (e && e.icon) ? String(e.icon) : String(fallbackIcon || appId || "");
            if (icon.length > 0) {
                var p = Quickshell.iconPath(icon, true);
                if (p && p.length > 0) return p;
            }
            if (appId) {
                var p2 = Quickshell.iconPath(String(appId), true);
                if (p2 && p2.length > 0) return p2;
            }
        } catch (e) {}
        return "";
    }

    function launchApp(appId) {
        var e = appEntry(appId);
        if (e && e.command && e.command.length > 0) {
            Quickshell.execDetached(e.command);
            return;
        }
        Quickshell.execDetached(["gtk-launch", String(appId)]);
    }

    component GlyphButton: Rectangle {
        id: btn
        property string icon: ""
        property color iconColor: theme ? theme.textSecondary : "#d7e3ec"
        property color baseColor: "transparent"
        property int iconSize: 18
        signal activated()

        width: 30
        height: 30
        radius: theme ? theme.radiusSm : 8
        color: mouse.pressed ? (theme ? theme.pressBg : "#263646")
            : (mouse.containsMouse ? (theme ? theme.hoverBg : "#1a2b3d") : baseColor)
        Behavior on color {
            ColorAnimation { duration: theme ? theme.durFast : 100 }
        }

        BitIcon {
            anchors.centerIn: parent
            name: btn.icon
            size: btn.iconSize
            color: btn.iconColor
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.activated()
        }
    }

    component WorkspaceDots: Row {
        spacing: 2
        Repeater {
            model: bar.niri ? bar.niri.workspaceDots : []
            delegate: Item {
                width: 20
                height: 30
                Rectangle {
                    anchors.centerIn: parent
                    width: modelData.active ? 18 : 7
                    height: 6
                    radius: 3
                    color: modelData.active ? theme.accent : theme.textSecondary
                    opacity: modelData.active ? 1.0 : (dotMouse.containsMouse ? 0.8 : 0.38)
                    Behavior on width {
                        NumberAnimation {
                            duration: theme.durBase
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: theme.curveStandard
                        }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: theme.durFast }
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

    component PinStrip: Row {
        spacing: 2
        Repeater {
            model: bar.pins
            delegate: Item {
                id: pin
                width: 30
                height: 30
                readonly property string iconSrc: bar.appIconSource(modelData.id, modelData.icon)
                readonly property string label: bar.appDisplayName(modelData.id)

                Rectangle {
                    anchors.fill: parent
                    radius: theme.radiusSm
                    color: pinMouse.containsMouse ? theme.hoverBg : "transparent"
                    Behavior on color { ColorAnimation { duration: theme.durFast } }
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

                Text {
                    anchors.centerIn: parent
                    visible: !pinImg.visible
                    text: pin.label.length > 0 ? pin.label.charAt(0).toUpperCase() : "?"
                    color: theme.textSecondary
                    font.family: theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: pinMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.launchApp(modelData.id)
                }
            }
        }
    }

    component TabItem: Rectangle {
        id: tab
        required property var modelData

        readonly property var col: modelData
        readonly property string iconSrc: bar.appIconSource(col.appId, "")
        readonly property string title: {
            var t = String(col.title || "");
            if (t.length > 0) return t;
            return bar.appDisplayName(col.appId);
        }
        readonly property string fallback: {
            var n = bar.appDisplayName(col.appId);
            return n.length > 0 ? n.charAt(0).toUpperCase() : "?";
        }

        width: Math.min(236, Math.max(130, contentRow.implicitWidth + 18 + 60))
        height: theme.tabHeight
        radius: theme.radiusSm + 1
        color: col.focused ? theme.tabActiveBg : (tabMouse.containsMouse ? theme.hoverBg : "transparent")
        border.width: col.focused ? 1 : 0
        border.color: theme.withAlpha(theme.accent, 0.35)
        opacity: col.focused ? 1.0 : 0.92

        Behavior on color {
            ColorAnimation { duration: theme.durBase }
        }
        Behavior on opacity {
            NumberAnimation { duration: theme.durFast }
        }

        Row {
            id: contentRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 7
            spacing: 6

            Item {
                width: 18
                height: 18
                anchors.verticalCenter: parent.verticalCenter

                Image {
                    id: tabIconImg
                    anchors.fill: parent
                    source: tab.iconSrc
                    sourceSize.width: 36
                    sourceSize.height: 36
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    visible: tab.iconSrc.length > 0 && status === Image.Ready
                }

                Rectangle {
                    anchors.centerIn: parent
                    visible: !tabIconImg.visible
                    width: 18
                    height: 18
                    radius: 5
                    color: tab.col.focused ? theme.accentContainer : theme.bgHighest

                    Text {
                        anchors.centerIn: parent
                        text: tab.fallback
                        color: tab.col.focused ? theme.accent : theme.textSecondary
                        font.family: theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }

                Rectangle {
                    visible: tab.col.count > 1
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: -3
                    anchors.bottomMargin: -3
                    width: 13
                    height: 13
                    radius: 6.5
                    color: theme.accent
                    z: 2

                    Text {
                        anchors.centerIn: parent
                        text: tab.col.count > 9 ? "9+" : String(tab.col.count)
                        color: theme.accentOn
                        font.family: theme.fontFamily
                        font.pixelSize: 8
                        font.weight: Font.Bold
                    }
                }
            }

            Text {
                id: tabTitle
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(122, Math.max(28, implicitWidth))
                text: tab.title
                color: tab.col.focused ? theme.accentContainerText : theme.textPrimary
                font.family: theme.fontFamily
                font.pixelSize: theme.fontSizeCompact
                font.weight: tab.col.focused ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
                maximumLineCount: 1
                wrapMode: Text.NoWrap
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            z: 2
            opacity: (tabMouse.containsMouse || tab.col.focused) ? 1.0 : 0.0
            enabled: opacity > 0.5

            Behavior on opacity { NumberAnimation { duration: theme.durFast } }

            Rectangle {
                id: maxBtn
                width: 18
                height: 18
                radius: 5
                color: maxMouse.containsMouse ? theme.pressBg : "transparent"
                BitIcon {
                    anchors.centerIn: parent
                    name: "maximize"
                    size: 13
                    color: tab.col.focused ? theme.accentContainerText : theme.textSecondary
                }
                MouseArea {
                    id: maxMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.niri.windowAction(tab.col.activeWindowId, "maximize-window-to-edges")
                }
            }

            Rectangle {
                id: colBtn
                width: 18
                height: 18
                radius: 5
                color: colMouse.containsMouse ? theme.pressBg : "transparent"
                BitIcon {
                    anchors.centerIn: parent
                    name: "column"
                    size: 13
                    color: tab.col.focused ? theme.accentContainerText : theme.textSecondary
                }
                MouseArea {
                    id: colMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.niri.setColumnWidth(tab.col.activeWindowId, theme.wideColumnPercent)
                }
            }

            Rectangle {
                id: closeBtn
                width: 18
                height: 18
                radius: 5
                color: closeMouse.containsMouse ? theme.pressBg : "transparent"
                BitIcon {
                    anchors.centerIn: parent
                    name: "dismiss"
                    size: 13
                    color: theme.error
                }
                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.niri.closeWindow(tab.col.activeWindowId)
                }
            }
        }

        MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            z: -1
            onClicked: bar.niri.focusWindow(tab.col.activeWindowId)
        }
    }

    property date now: new Date()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: bar.now = new Date()
    }

    Rectangle {
        anchors.fill: parent
        color: theme.glassBg

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: theme.glassBorder
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 10
        spacing: 6

        GlyphButton {
            icon: "apps"
            iconSize: 18
            onActivated: launchApp("bitcubo-launcher")
        }

        WorkspaceDots {
            Layout.alignment: Qt.AlignVCenter
        }

        PinStrip {
            Layout.alignment: Qt.AlignVCenter
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.preferredHeight: 20
            Layout.alignment: Qt.AlignVCenter
            color: theme.separator
        }

        Row {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            clip: true
            height: theme.tabHeight

            Repeater {
                model: bar.niri ? bar.niri.activeColumns : []
                delegate: TabItem {
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        GlyphButton {
            icon: "add"
            iconSize: 17
            onActivated: Quickshell.execDetached(["bitcubo-web", "open", "chrome://newtab/"])
        }

        Item { Layout.fillWidth: true }

        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDateTime(bar.now, "HH:mm")
                color: theme.textPrimary
                font.family: theme.fontFamily
                font.pixelSize: theme.fontSizeCompact
                font.weight: Font.DemiBold
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDateTime(bar.now, "ddd, dd MMM")
                color: theme.textSecondary
                font.family: theme.fontFamily
                font.pixelSize: theme.fontSizeCaption
                font.weight: Font.Medium
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: theme.accent
            }
        }
    }
}
