pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Bluetooth
import Quickshell.Networking
import "../bitcubo-ui"

// Estado de sistema compartilhado entre a barra (cluster de status) e o
// Control Center: áudio (PipeWire), Bluetooth, rede (NetworkManager) e bateria
// (UPower). Tudo reativo; ausência de hardware vira estado nulo/indisponível.
QtObject {
    id: root

    property PwObjectTracker audioTracker: PwObjectTracker {
        id: audioTracker
        objects: [Pipewire.defaultAudioSink]
    }

    // ── Áudio ───────────────────────────────────────────────────────────
    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var audio: (root.audioSink && root.audioSink.audio) ? root.audioSink.audio : null
    readonly property bool hasAudio: root.audio !== null
    readonly property bool audioMuted: root.audio ? root.audio.muted === true : false
    readonly property int volumePercent: root.audio
        ? Math.round(Math.max(0, Math.min(1, Number(root.audio.volume) || 0)) * 100)
        : 0

    function setVolume(value) {
        if (!root.audio)
            return;
        root.audio.volume = Math.max(0, Math.min(1, Number(value) || 0));
    }

    function adjustVolume(delta) {
        if (!root.audio)
            return;
        root.setVolume((Number(root.audio.volume) || 0) + Number(delta || 0));
    }

    function toggleMute() {
        if (root.audio)
            root.audio.muted = !root.audioMuted;
    }

    // ── Bluetooth ───────────────────────────────────────────────────────
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btAvailable: root.btAdapter !== null
    readonly property bool btEnabled: root.btAvailable && root.btAdapter.enabled === true

    function toggleBluetooth() {
        if (root.btAvailable)
            root.btAdapter.enabled = !root.btEnabled;
    }

    // ── Rede ────────────────────────────────────────────────────────────
    readonly property var netDevices: (Networking && Networking.devices) ? (Networking.devices.values || []) : []

    readonly property var wifiDevice: {
        var list = root.netDevices || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].type === DeviceType.Wifi)
                return list[i];
        }
        return null;
    }
    readonly property bool wifiAvailable: root.wifiDevice !== null
    readonly property bool wifiEnabled: root.wifiAvailable && Networking.wifiEnabled === true

    function toggleWifi() {
        if (root.wifiAvailable)
            Networking.wifiEnabled = !root.wifiEnabled;
    }

    readonly property var netSummary: {
        var list = root.netDevices || [];
        var result = { "connected": false, "name": "", "type": "", "wifiName": "", "wifiSignal": 0 };
        for (var i = 0; i < list.length; i++) {
            var d = list[i];
            if (!d || d.connected !== true)
                continue;
            var isWifi = d.type === DeviceType.Wifi;
            var iface = String(d.name || "");
            if (iface.toLowerCase() === "lo")
                continue;
            var name = "";
            if (isWifi && d.networks) {
                var nets = d.networks.values || [];
                for (var j = 0; j < nets.length; j++) {
                    if (nets[j] && nets[j].connected === true) {
                        name = String(nets[j].name || "");
                        result.wifiName = name;
                        result.wifiSignal = Number(nets[j].signalStrength || 0);
                        break;
                    }
                }
            } else if (!isWifi && d.network && d.network.name) {
                name = String(d.network.name);
            }
            if (name.length === 0)
                name = iface;
            if (name.length === 0)
                continue;
            if (!result.connected || (!isWifi && result.type === "wifi")) {
                result.connected = true;
                result.name = name;
                result.type = isWifi ? "wifi" : "wired";
            }
        }
        return result;
    }

    readonly property var wifiNetworks: {
        var dev = root.wifiDevice;
        if (!dev || !dev.networks)
            return [];
        var raw = dev.networks.values || [];
        var map = ({});
        for (var i = 0; i < raw.length; i++) {
            var n = raw[i];
            if (!n)
                continue;
            var name = String(n.name || "").trim();
            if (name.length === 0)
                continue;
            var prev = map[name];
            if (!prev || n.connected === true
                || (prev.connected !== true && Number(n.signalStrength || 0) > Number(prev.signalStrength || 0)))
                map[name] = n;
        }
        var out = [];
        for (var key in map)
            out.push(map[key]);
        out.sort(function(a, b) {
            if ((a.connected === true) !== (b.connected === true))
                return a.connected === true ? -1 : 1;
            if ((a.known === true) !== (b.known === true))
                return a.known === true ? -1 : 1;
            var d = Number(b.signalStrength || 0) - Number(a.signalStrength || 0);
            if (d !== 0)
                return d;
            return String(a.name || "").toLowerCase().localeCompare(String(b.name || "").toLowerCase());
        });
        return out;
    }

    // Signal strength no Quickshell: 0.0–1.0. Mapeia para os 4 níveis dos
    // ícones Fluent WiFi (wifi-1 = ponto/fraco, wifi-4 = cheio/forte).
    function wifiLevel(strength) {
        var s = Number(strength);
        if (!isFinite(s) || s < 0)
            s = 0;
        if (s > 1)
            s = s / 100;
        s = Math.max(0, Math.min(1, s));
        if (s >= 0.75)
            return 4;
        if (s >= 0.5)
            return 3;
        if (s >= 0.25)
            return 2;
        return 1;
    }

    function wifiIconFor(strength) {
        return "wifi-" + root.wifiLevel(strength);
    }

    readonly property var connectedWifi: {
        var list = root.wifiNetworks || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].connected === true)
                return list[i];
        }
        return null;
    }

    readonly property string connectedWifiIcon: {
        if (root.netSummary.type === "wifi" && root.netSummary.connected) {
            var sig = root.connectedWifi
                ? Number(root.connectedWifi.signalStrength || 0)
                : Number(root.netSummary.wifiSignal || 0);
            return root.wifiIconFor(sig);
        }
        if (root.connectedWifi)
            return root.wifiIconFor(root.connectedWifi.signalStrength);
        return "wifi";
    }

    function connectWifi(network, psk) {
        if (!network)
            return;
        try {
            if (psk !== undefined && psk !== null && String(psk).length > 0)
                network.connectWithPsk(String(psk));
            else
                network.connect();
        } catch (e) {}
    }

    function wifiNeedsPassword(network) {
        if (!network)
            return false;
        if (network.security === WifiSecurityType.Open || network.security === WifiSecurityType.Owe)
            return false;
        return network.known !== true;
    }

    function scanWifi(enable) {
        if (root.wifiAvailable) {
            try {
                root.wifiDevice.scannerEnabled = enable === true;
            } catch (e) {}
        }
    }

    // ── Bluetooth (dispositivos) ────────────────────────────────────────
    readonly property var btDevices: {
        if (!root.btAvailable || !root.btAdapter || !root.btAdapter.devices)
            return [];
        var raw = root.btAdapter.devices.values || [];
        var out = [];
        for (var i = 0; i < raw.length; i++) {
            var d = raw[i];
            if (!d)
                continue;
            var nm = String(d.name || d.deviceName || "").trim();
            if (nm.length === 0 && d.connected !== true && d.paired !== true && d.bonded !== true)
                continue;
            out.push(d);
        }
        out.sort(function(a, b) {
            if ((a.connected === true) !== (b.connected === true))
                return a.connected === true ? -1 : 1;
            var ap = a.paired === true || a.bonded === true;
            var bp = b.paired === true || b.bonded === true;
            if (ap !== bp)
                return ap ? -1 : 1;
            return String(a.name || a.deviceName || a.address || "").toLowerCase()
                .localeCompare(String(b.name || b.deviceName || b.address || "").toLowerCase());
        });
        return out;
    }

    function scanBluetooth(enable) {
        if (root.btAvailable) {
            try {
                root.btAdapter.discovering = enable === true;
            } catch (e) {}
        }
    }

    function activateBluetoothDevice(device) {
        if (!device)
            return;
        try {
            if (device.connected === true)
                device.disconnect();
            else if (device.paired === true || device.bonded === true)
                device.connect();
            else
                device.pair();
        } catch (e) {}
    }

    // ── Bateria ─────────────────────────────────────────────────────────
    readonly property var battery: UPower.displayDevice
    readonly property bool batteryVisible: root.battery !== null && root.battery.isLaptopBattery === true
    readonly property int batteryPercent: {
        if (!root.battery)
            return 0;
        var raw = Number(root.battery.percentage);
        if (!isFinite(raw) || raw < 0)
            raw = 0;
        // Quickshell expõe percentage normalizado (0.0–1.0); versões antigas
        // podiam expor 0–100 — aceita ambos sem mostrar 1% com bateria cheia.
        var pct = raw <= 1.0 ? raw * 100 : raw;
        return Math.max(0, Math.min(100, Math.round(pct)));
    }
    readonly property bool batteryCharging: root.battery !== null
        && (root.battery.state === UPowerDeviceState.Charging || root.battery.state === UPowerDeviceState.FullyCharged)
    // 0 = normal, 1 = baixa (<=30%), 2 = crítica (<=15%)
    readonly property int batteryLevel: root.batteryPercent <= 15 ? 2 : (root.batteryPercent <= 30 ? 1 : 0)
    // Nível visual do ícone (Fluent Battery 0..10), como os níveis do Wi-Fi:
    // 98% -> battery-10 (cheio), 4% -> battery-0 (vazio).
    readonly property int batteryFillLevel: Math.max(0, Math.min(10,
        Math.round(root.batteryPercent / 10)))
    readonly property string batteryIcon: root.batteryCharging
        ? "battery-charge"
        : "battery-" + String(root.batteryFillLevel)
    readonly property bool onBattery: root.batteryVisible && root.battery !== null
        && root.battery.state === UPowerDeviceState.Discharging

    // Suporte a hibernação (logind CanHibernate: yes/challenge).
    property bool hibernateSupported: false
    property Process hibernateProbe: Process {
        command: [
            "sh", "-c",
            "busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanHibernate 2>/dev/null || true"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = String(text || "");
                root.hibernateSupported = t.indexOf('"yes"') >= 0 || t.indexOf('"challenge"') >= 0;
            }
        }
    }
    Component.onCompleted: root.hibernateProbe.running = true

    // ── Manter acordado (idle inhibit) ──────────────────────────────────
    // Estado de sessão (não persiste entre reinícios): inibe idle via
    // zwp_idle_inhibitor_v1 no compositor; 0 min = sem limite.
    property bool keepAwake: false
    property int keepAwakeMinutes: 0
    property double keepAwakeUntil: 0
    property int keepAwakeRemainingSec: 0
    signal keepAwakeFeedback(bool enabled, int minutes)

    property Timer keepAwakeTicker: Timer {
        id: keepAwakeTicker
        interval: 1000
        repeat: true
        onTriggered: {
            if (!root.keepAwake || root.keepAwakeUntil <= 0)
                return;
            var left = Math.ceil((root.keepAwakeUntil - Date.now()) / 1000);
            if (left <= 0)
                root.setKeepAwake(false, 0);
            else
                root.keepAwakeRemainingSec = left;
        }
    }

    function setKeepAwake(enabled, minutes) {
        var on = enabled === true;
        var mins = Number(minutes);
        if (!isFinite(mins) || mins < 0)
            mins = 0;
        mins = Math.round(mins);
        root.keepAwake = on;
        if (!on) {
            root.keepAwakeMinutes = 0;
            root.keepAwakeUntil = 0;
            root.keepAwakeRemainingSec = 0;
            root.keepAwakeTicker.stop();
        } else {
            root.keepAwakeMinutes = mins;
            if (mins > 0) {
                root.keepAwakeUntil = Date.now() + mins * 60000;
                root.keepAwakeRemainingSec = mins * 60;
                root.keepAwakeTicker.restart();
            } else {
                root.keepAwakeUntil = 0;
                root.keepAwakeRemainingSec = 0;
                root.keepAwakeTicker.stop();
            }
        }
        root.keepAwakeFeedback(root.keepAwake, root.keepAwakeMinutes);
    }

    function toggleKeepAwake() {
        if (root.keepAwake)
            root.setKeepAwake(false, 0);
        else
            root.setKeepAwake(true, 0);
    }

    function setKeepAwakeMinutes(minutes) {
        var mins = Number(minutes);
        if (!isFinite(mins) || mins < 0)
            mins = 0;
        root.setKeepAwake(true, mins);
    }
}
