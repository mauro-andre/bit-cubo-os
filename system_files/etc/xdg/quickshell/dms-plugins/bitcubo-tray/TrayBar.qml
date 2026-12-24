import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins

// Bit Cubo Tray — system tray with system-level click toggle.
// Left click focuses/closes the app window instead of relying on each item's Activate behavior.
PluginComponent {
    id: root

    layerNamespacePlugin: "bitcubo-tray"

    readonly property string toggleHelper: "/usr/libexec/bit-cubo/tray-toggle.py"
    readonly property int iconPx: Math.max(16, Math.round(root.iconSizeLarge * 1.15))
    readonly property int cellSize: root.iconPx + 10

    property int _trayRevision: 0
    property int _trayOrderTrigger: 0

    Connections {
        target: SystemTray.items
        function onObjectInsertedPost() { root._trayRevision++; }
        function onObjectRemovedPost() { root._trayRevision++; }
    }

    Connections {
        target: SessionData
        function onTrayItemOrderChanged() { root._trayOrderTrigger++; }
    }

    readonly property var allTrayItems: {
        root._trayRevision;
        return TrayMenuManager.filterHidden(SystemTray.items.values);
    }
    readonly property var sortedTrayItems: {
        root._trayRevision;
        root._trayOrderTrigger;
        return TrayMenuManager.sortByPreferredOrder(root.allTrayItems, SessionData.trayItemOrder);
    }

    function trayIconSource(item) {
        return TrayMenuManager.iconSourceFor(item);
    }

    function toggleItem(item) {
        if (!item)
            return;
        Quickshell.execDetached([
            root.toggleHelper,
            String(item.id || ""),
            String(item.tooltipTitle || item.title || "")
        ]);
    }

    function openTrayMenu(item, anchorItem) {
        if (!item || !anchorItem)
            return;
        const p = anchorItem.mapToItem(null, anchorItem.width / 2, anchorItem.height);
        const screen = root.parentScreen;
        const x = p.x + (screen?.x ?? 0);
        const y = p.y + (screen?.y ?? 0);
        const edge = root.axis?.edge ?? "top";
        if (item.hasMenu) {
            trayMenu.openFor(item, x, y, screen, edge);
            return;
        }
        TrayMenuManager.callContextMenuFallback(item.id, Math.round(x), Math.round(y));
    }

    DContextMenu {
        id: trayMenu

        property var trayItem: null

        layerNamespace: "dms:bitcubo-tray-menu"
        customContentWidth: Theme.fieldDefaultWidth
        menuEdge: "top"

        onOpenStateChanged: {
            const screenName = root.parentScreen?.name;
            if (!screenName)
                return;
            if (openState) {
                TrayMenuManager.registerMenu(screenName, { close: () => trayMenu.hide() });
            } else {
                TrayMenuManager.unregisterMenu(screenName);
                customContentItem?.clearState?.();
            }
        }

        Component.onDestruction: {
            if (openState && root.parentScreen?.name)
                TrayMenuManager.unregisterMenu(root.parentScreen.name);
        }

        onBackdropRightClicked: hide()

        function openFor(item, targetX, targetY, screen, edge) {
            trayItem = item;
            const h = item?.menu ?? null;
            if (h && typeof h.updateLayout === "function")
                h.updateLayout();
            menuEdge = edge || "top";
            let menuX = targetX;
            let menuY = targetY;
            switch (menuEdge) {
            case "bottom":
                menuX = targetX - effectiveMenuWidth / 2;
                menuY = targetY - Theme.spacingXS;
                break;
            case "left":
                menuX = targetX + Theme.spacingXS;
                menuY = targetY;
                break;
            case "right":
                menuX = targetX - Theme.spacingXS;
                menuY = targetY;
                break;
            case "top":
            default:
                menuX = targetX - effectiveMenuWidth / 2;
                menuY = targetY + Theme.spacingXS;
                break;
            }
            open(screen, menuX, menuY, false);
            originX = targetX;
            originY = targetY;
            customContentItem?.clearState?.();
        }

        Timer {
            id: closeTimer
            interval: Timing.settleShort
            repeat: false
            onTriggered: trayMenu.hide()
        }

        customContent: Component {
            BitCuboTrayMenuContent {
                width: trayMenu.customContentWidth
                trayItem: trayMenu.trayItem
                menuHandle: trayMenu.trayItem?.menu ?? null
                onCloseRequested: trayMenu.hide()
                onActionTriggered: closeTimer.restart()
            }
        }
    }

    component TrayIconButton: Item {
        id: cell

        property var trayItem: null
        property string source: root.trayIconSource(trayItem)
        property string fallbackSource: ""
        property bool hasImage: false

        width: root.cellSize
        height: root.cellSize

        onSourceChanged: {
            fallbackSource = "";
            hasImage = false;
        }

        Rectangle {
            id: pill
            anchors.centerIn: parent
            width: root.iconPx + 8
            height: root.iconPx + 8
            radius: Theme.cornerRadiusS
            color: mouseArea.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.08) : "transparent"
        }

        IconImage {
            id: iconImg
            anchors.centerIn: parent
            width: root.iconPx
            height: root.iconPx
            source: cell.fallbackSource || cell.source
            smooth: true
            mipmap: true
            asynchronous: true
            visible: status === Image.Ready || (status === Image.Loading && cell.hasImage)
            onStatusChanged: {
                if (status !== Image.Loading)
                    cell.hasImage = status === Image.Ready;
                if (status !== Image.Error || cell.fallbackSource)
                    return;
                const requested = cell.source;
                TrayMenuManager.resolveIconFallback(cell.trayItem?.icon, url => {
                    if (cell.source !== requested)
                        return;
                    cell.fallbackSource = url;
                });
            }
        }

        StyledText {
            anchors.centerIn: parent
            visible: !iconImg.visible
            text: {
                const itemId = cell.trayItem?.id || "";
                return itemId ? itemId.charAt(0).toUpperCase() : "?";
            }
            font.pixelSize: 11
            font.weight: Font.Medium
            color: Theme.surfaceText
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor

            onClicked: mouse => {
                if (!cell.trayItem)
                    return;
                if (mouse.button === Qt.RightButton) {
                    root.openTrayMenu(cell.trayItem, cell);
                    return;
                }
                if (mouse.button === Qt.LeftButton) {
                    if (cell.trayItem.onlyMenu) {
                        if (cell.trayItem.hasMenu)
                            root.openTrayMenu(cell.trayItem, cell);
                        return;
                    }
                    root.toggleItem(cell.trayItem);
                }
            }
        }
    }

    horizontalBarPill: Component {
        Item {
            implicitWidth: trayRow.implicitWidth
            implicitHeight: trayRow.implicitHeight

            Row {
                id: trayRow
                spacing: 2

                Repeater {
                    model: root.sortedTrayItems
                    delegate: TrayIconButton {
                        trayItem: modelData
                    }
                }
            }
        }
    }

    verticalBarPill: Component {
        Item {
            implicitWidth: trayColumn.implicitWidth
            implicitHeight: trayColumn.implicitHeight

            Column {
                id: trayColumn
                spacing: 2

                Repeater {
                    model: root.sortedTrayItems
                    delegate: TrayIconButton {
                        trayItem: modelData
                    }
                }
            }
        }
    }
}
