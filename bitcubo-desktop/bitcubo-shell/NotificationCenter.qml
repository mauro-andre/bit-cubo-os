import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../bitcubo-ui"

// Central de notificações do Bit Cubo Shell (overlay à direita, abaixo da barra).
PanelWindow {
    id: center

    property bool opened: false
    property bool contentShown: false
    property real slide: 16
    property var collapsedGroups: ({})

    WlrLayershell.namespace: "bitcubo-shell-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: center.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true; bottom: true }
    margins { top: 0; left: 0; right: 0; bottom: 0 }
    color: "transparent"
    visible: center.opened
    focusable: true
    exclusionMode: ExclusionMode.Ignore

    // Blur real do compositor (ext-background-effect-v1) apenas atrás do cartão.
    BackgroundEffect.blurRegion: Region {
        item: panel
        radius: Theme.radiusLg
    }

    Behavior on slide {
        NumberAnimation {
            duration: Theme.effectiveDurBase
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curveStandard
        }
    }

    Timer {
        id: hideTimer
        interval: Math.max(60, Theme.effectiveDurFast)
        repeat: false
        onTriggered: {
            if (!center.contentShown)
                center.opened = false;
        }
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (center.opened)
                focusCatcher.forceActiveFocus();
        }
    }

    function sourceNameFor(n) {
        if (!n)
            return "";
        var name = String(n.appName || "").trim();
        if (name.length > 0)
            return name;
        var d = String(n.desktopEntry || "").trim();
        if (d.length > 0)
            return d.replace(/\.desktop$/, "");
        return I18n.tr("notifications.title");
    }

    function iconSrcFor(n) {
        if (!n)
            return "";
        var icon = n.appIcon && String(n.appIcon).length > 0
            ? String(n.appIcon)
            : String(n.desktopEntry || "");
        if (icon.length === 0)
            return "";
        try {
            return Quickshell.iconPath(icon, true);
        } catch (e) {
            return "";
        }
    }

    function groupKeyFor(n) {
        if (!n)
            return "";
        var d = String(n.desktopEntry || "").trim().replace(/\.desktop$/, "").toLowerCase();
        if (d.length > 0)
            return d;
        var icon = String(n.appIcon || "").trim().toLowerCase();
        if (icon.length > 0)
            return icon;
        return center.sourceNameFor(n).toLowerCase();
    }

    readonly property var groupedItems: {
        var src = Notifier.items || [];
        var order = [];
        var map = ({});
        for (var i = 0; i < src.length; i++) {
            var n = src[i];
            if (!n)
                continue;
            var key = center.groupKeyFor(n);
            if (!map[key]) {
                map[key] = {
                    "key": key,
                    "name": center.sourceNameFor(n),
                    "iconSrc": center.iconSrcFor(n),
                    "items": []
                };
                order.push(key);
            }
            map[key].items.push(n);
        }
        var out = [];
        for (var j = 0; j < order.length; j++)
            out.push(map[order[j]]);
        return out;
    }

    function isGroupCollapsed(key) {
        return !!(center.collapsedGroups && center.collapsedGroups[key]);
    }

    function toggleGroup(key) {
        var next = ({});
        var cur = center.collapsedGroups || ({});
        for (var k in cur)
            next[k] = cur[k];
        next[key] = !next[key];
        center.collapsedGroups = next;
    }

    function open() {
        hideTimer.stop();
        center.opened = true;
        center.contentShown = false;
        center.slide = 16;
        Qt.callLater(function() {
            if (center.opened) {
                center.contentShown = true;
                center.slide = 0;
                focusTimer.restart();
            }
        });
    }

    function close() {
        if (!center.opened)
            return;
        center.contentShown = false;
        center.slide = 16;
        hideTimer.restart();
    }

    function toggle() {
        if (center.opened && center.contentShown)
            center.close();
        else
            center.open();
    }

    Item {
        id: focusCatcher
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: center.close()
    }

    // Sem scrim: a central de notificações é uma camada passiva/glanceable.
    // O MouseArea transparente só fecha ao clicar fora (como o DMS; scrim fica
    // reservado para modais como o launcher).
    MouseArea {
        anchors.fill: parent
        onClicked: center.close()
    }

    Item {
        id: panel
        width: Math.min(390, center.width - 12)
        height: {
            if (Notifier.items.length === 0)
                return 190;
            var estimated = 51 + center.groupedItems.length * 36 + Notifier.items.length * 102 + 12;
            return Math.min(center.height - Theme.barHeight - 18, Math.min(560, estimated));
        }
        x: Math.round(center.width - width - 6 + center.slide)
        y: Theme.barHeight + 6
        opacity: center.contentShown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.effectiveDurBase
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curveDecelerate
            }
        }

        // bloqueia cliques no cartão de chegarem ao MouseArea de "clicar fora"
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        GlassSurface {
            anchors.fill: parent
            glassRadius: Theme.radiusLg
            tint: Theme.glassPopup
        }

        Column {
            anchors.fill: parent
            spacing: 0
            z: 1

            // Cabeçalho
            Item {
                width: parent.width
                height: 51

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 8
                    spacing: 6

                    BitIcon {
                        name: "bell"
                        size: 18
                        color: Theme.textSecondary
                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.tr("notifications.title")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodyStrongSize
                        font.weight: Theme.bodyStrongWeight
                        elide: Text.ElideRight
                    }

                    BitChip {
                        icon: "bell-off"
                        label: I18n.tr("notifications.dnd")
                        selected: Config.dnd
                        chipHeight: 28
                        onClicked: Config.toggleDnd()
                    }

                    IconButton {
                        visible: Notifier.items.length > 0
                        icon: "delete"
                        iconSize: 16
                        buttonSize: 28
                        destructive: true
                        accessibleName: I18n.tr("notifications.clearAll")
                        onClicked: Notifier.dismissAll()
                    }

                    IconButton {
                        icon: "close"
                        iconSize: 15
                        buttonSize: 28
                        accessibleName: I18n.tr("bar.close")
                        onClicked: center.close()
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
                height: parent.height - 51

                ListView {
                    id: notifList
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    spacing: 6
                    model: center.groupedItems
                    boundsBehavior: Flickable.StopAtBounds
                    KineticScroll { flickable: notifList }

                    delegate: Column {
                        id: groupCol
                        property var group: modelData
                        width: notifList.width
                        spacing: 6

                        // Cabeçalho do grupo de notificações do app
                        RowLayout {
                            width: parent.width
                            height: 28
                            spacing: 4

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                radius: Theme.radiusSm
                                color: groupMouse.containsMouse ? Theme.hoverBg : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    spacing: 6

                                    BitIcon {
                                        name: "chevron-down"
                                        size: 14
                                        color: Theme.textSecondary
                                        rotation: center.isGroupCollapsed(groupCol.group.key) ? -90 : 0
                                    }

                                    Item {
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18

                                        Image {
                                            id: groupIcon
                                            anchors.fill: parent
                                            source: groupCol.group.iconSrc
                                            sourceSize.width: 36
                                            sourceSize.height: 36
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                            visible: groupCol.group.iconSrc.length > 0 && status === Image.Ready
                                        }

                                        BitIcon {
                                            anchors.centerIn: parent
                                            visible: !groupIcon.visible
                                            name: "bell"
                                            size: 15
                                            color: Theme.textSecondary
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: groupCol.group.name
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactStrongSize
                                        font.weight: Theme.compactStrongWeight
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Rectangle {
                                        implicitWidth: countLabel.implicitWidth + 12
                                        implicitHeight: 18
                                        radius: 9
                                        color: Theme.withAlpha(Theme.bgHighest, 0.7)

                                        Text {
                                            id: countLabel
                                            anchors.centerIn: parent
                                            text: String(groupCol.group.items.length)
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.captionSize
                                            font.weight: Theme.captionStrongWeight
                                        }
                                    }
                                }

                                MouseArea {
                                    id: groupMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: center.toggleGroup(groupCol.group.key)
                                }
                            }

                            IconButton {
                                icon: "delete"
                                iconSize: 13
                                buttonSize: 24
                                destructive: true
                                accessibleName: I18n.tr("notifications.clearGroup")
                                onClicked: Notifier.dismissMany(groupCol.group.items)
                            }
                        }

                        Repeater {
                            model: center.isGroupCollapsed(groupCol.group.key) ? [] : groupCol.group.items

                            delegate: Rectangle {
                                id: cardItem
                                readonly property var notif: modelData
                                readonly property string iconSrc: center.iconSrcFor(notif)
                                readonly property string sourceName: center.sourceNameFor(notif)

                                width: groupCol.width
                                height: cardCol.implicitHeight + 18
                                radius: Theme.radiusMd
                                color: Theme.withAlpha(Theme.bgHigh, Theme.dark ? 0.55 : 0.55)
                                border.width: 1
                                border.color: Theme.withAlpha(Theme.outline, 0.55)

                                Column {
                                    id: cardCol
                                    x: 10
                                    y: 9
                                    width: parent.width - 20
                                    spacing: 4

                                    RowLayout {
                                        width: parent.width
                                        spacing: 6

                                        Item {
                                            Layout.preferredWidth: 18
                                            Layout.preferredHeight: 18

                                            Image {
                                                id: notifIconImg
                                                anchors.fill: parent
                                                source: cardItem.iconSrc
                                                sourceSize.width: 36
                                                sourceSize.height: 36
                                                fillMode: Image.PreserveAspectFit
                                                smooth: true
                                                visible: cardItem.iconSrc.length > 0 && status === Image.Ready
                                            }

                                            BitIcon {
                                                anchors.centerIn: parent
                                                visible: !notifIconImg.visible
                                                name: "bell"
                                                size: 16
                                                color: Theme.textSecondary
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: cardItem.sourceName
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.captionSize
                                            font.weight: Theme.captionWeight
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        Text {
                                            text: Notifier.timeFor(cardItem.notif)
                                            color: Theme.textSecondary
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.captionSize
                                            font.weight: Theme.captionWeight
                                        }

                                        IconButton {
                                            icon: "close"
                                            iconSize: 11
                                            buttonSize: 20
                                            iconColor: Theme.textSecondary
                                            accessibleName: I18n.tr("notifications.dismiss")
                                            onClicked: Notifier.dismiss(cardItem.notif)
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        visible: text.length > 0
                                        text: cardItem.notif ? String(cardItem.notif.summary || "") : ""
                                        textFormat: Text.PlainText
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactStrongSize
                                        font.weight: Theme.compactStrongWeight
                                        wrapMode: Text.WordWrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        visible: text.length > 0
                                        text: cardItem.notif ? String(cardItem.notif.body || "") : ""
                                        textFormat: Text.PlainText
                                        color: Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.compactSize
                                        font.weight: Theme.compactWeight
                                        wrapMode: Text.WordWrap
                                        maximumLineCount: 4
                                        elide: Text.ElideRight
                                    }

                                    Row {
                                        visible: cardItem.notif && cardItem.notif.actions && cardItem.notif.actions.length > 0
                                        spacing: 6

                                        Repeater {
                                            model: cardItem.notif && cardItem.notif.actions ? cardItem.notif.actions : []

                                            delegate: BitChip {
                                                chipHeight: 24
                                                label: modelData.text || ""
                                                onClicked: {
                                                    try {
                                                        modelData.invoke();
                                                    } catch (err) {}
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    visible: Notifier.items.length === 0
                    spacing: 8

                    BitIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "bell"
                        size: 28
                        color: Theme.withAlpha(Theme.textSecondary, 0.8)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: I18n.tr("notifications.empty")
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.bodySize
                        font.weight: Theme.bodyWeight
                    }
                }
            }
        }
    }
}
