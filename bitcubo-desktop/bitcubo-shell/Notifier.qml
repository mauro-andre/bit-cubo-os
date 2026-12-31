pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../bitcubo-ui"

// Estado global de notificações do Bit Cubo Shell:
// - NotificationServer (org.freedesktop.Notifications) com histórico (tracked);
// - DND persistido em Config (notifications.dnd);
// - fila de toasts (um por vez, 5s, pausa no hover);
// - contagem por app para badges nas abas.
QtObject {
    id: root

    property var items: []
    property var currentToast: null
    property var toastQueue: []
    property var timestamps: ({})
    property int toastSeq: 0

    readonly property bool dnd: Config.dnd
    readonly property int count: root.items.length

    property NotificationServer server: NotificationServer {
        id: server

        bodySupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        keepOnReload: true

        onNotification: function(notification) {
            if (!notification)
                return;
            notification.tracked = true;
            root.timestamps[String(notification.id)] = Date.now();
            try {
                notification.closed.connect(function(reason) {
                    Qt.callLater(function() {
                        root.refreshItems();
                    });
                });
            } catch (e) {}
            root.refreshItems();
            Qt.callLater(function() {
                root.refreshItems();
            });
            if (!Config.dnd)
                root.enqueueToast(notification);
        }
    }

    property Timer toastTimer: Timer {
        id: toastTimer
        interval: 5000
        repeat: false
        onTriggered: root.advanceToast()
    }

    Component.onCompleted: {
        try {
            root.server.trackedNotifications.valuesChanged.connect(root.refreshItems);
        } catch (e) {}
        root.refreshItems();
    }

    function refreshItems() {
        var src = root.server.trackedNotifications.values || [];
        var arr = [];
        for (var i = 0; i < src.length; i++) {
            if (src[i])
                arr.push(src[i]);
        }
        root.items = arr;
        if (root.currentToast && arr.indexOf(root.currentToast) === -1) {
            toastTimer.stop();
            root.currentToast = null;
            if (root.toastQueue.length > 0)
                root.nextToast();
        }
    }

    function timeFor(notification) {
        if (!notification)
            return "";
        var ts = root.timestamps[String(notification.id)];
        var d = ts ? new Date(ts) : new Date();
        return Qt.formatDateTime(d, "HH:mm");
    }

    function dismiss(notification) {
        if (!notification)
            return;
        try {
            notification.dismiss();
        } catch (e) {}
        Qt.callLater(function() {
            root.refreshItems();
        });
    }

    function dismissMany(list) {
        if (!list || !list.length)
            return;
        for (var i = 0; i < list.length; i++) {
            try {
                list[i].dismiss();
            } catch (e) {}
        }
        Qt.callLater(function() {
            root.refreshItems();
        });
    }

    function dismissAll() {
        toastTimer.stop();
        root.currentToast = null;
        root.toastQueue = [];
        var list = (root.items || []).slice();
        for (var i = 0; i < list.length; i++) {
            try {
                list[i].dismiss();
            } catch (e) {}
        }
        Qt.callLater(function() {
            root.refreshItems();
        });
    }

    // ── Toasts ──────────────────────────────────────────────────────────

    function enqueueToast(notification) {
        if (!notification)
            return;
        var q = (root.toastQueue || []).slice();
        q.push(notification);
        root.toastQueue = q;
        if (!root.currentToast)
            root.nextToast();
    }

    function nextToast() {
        toastTimer.stop();
        var q = root.toastQueue || [];
        if (q.length > 0) {
            var next = q[0];
            var rest = [];
            for (var i = 1; i < q.length; i++)
                rest.push(q[i]);
            root.toastQueue = rest;
            root.currentToast = next;
            root.toastSeq++;
            toastTimer.restart();
        } else {
            root.currentToast = null;
        }
    }

    function advanceToast() {
        root.nextToast();
    }

    function dismissCurrentToast() {
        var n = root.currentToast;
        root.nextToast();
        if (n)
            root.dismiss(n);
    }

    function pauseToast() {
        toastTimer.stop();
    }

    function resumeToast() {
        if (root.currentToast)
            toastTimer.restart();
    }

    // ── Badges por app ──────────────────────────────────────────────────

    function normKey(value) {
        var s = String(value || "").trim().toLowerCase();
        if (s.indexOf("file://") === 0)
            s = s.slice(7);
        var slash = s.lastIndexOf("/");
        if (slash >= 0)
            s = s.slice(slash + 1);
        if (s.length > 8 && s.slice(-8) === ".desktop")
            s = s.slice(0, -8);
        s = s.replace(/\.(svg|png|jpg|jpeg|xpm|ico)$/, "");
        return s;
    }

    function appKeys(appId) {
        var keys = ({});
        function add(v) {
            var k = root.normKey(v);
            if (k.length > 0)
                keys[k] = true;
        }
        add(appId);
        try {
            if (typeof DesktopEntries !== "undefined" && DesktopEntries.heuristicLookup) {
                var e = DesktopEntries.heuristicLookup(String(appId || ""));
                if (e) {
                    add(e.id);
                    add(e.name);
                    add(e.startupClass);
                    add(e.icon);
                }
            }
        } catch (err) {}
        if (appId === "bitcubo-web") {
            add("bit cubo web");
            add("chromium-browser");
            add("bitcubo-web");
        }
        return keys;
    }

    function countForApp(appId) {
        var keys = root.appKeys(appId);
        var list = root.items || [];
        var total = 0;
        for (var i = 0; i < list.length; i++) {
            var n = list[i];
            if (!n)
                continue;
            var candidates = [n.desktopEntry, n.appName, n.appIcon];
            for (var j = 0; j < candidates.length; j++) {
                var k = root.normKey(candidates[j]);
                if (k.length > 0 && keys[k]) {
                    total++;
                    break;
                }
            }
        }
        return total;
    }
}
