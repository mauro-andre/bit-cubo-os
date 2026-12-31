pragma Singleton

import QtQuick
import Quickshell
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
        var result = { "connected": false, "name": "", "type": "", "wifiName": "" };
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

    // ── Bateria ─────────────────────────────────────────────────────────
    readonly property var battery: UPower.displayDevice
    readonly property bool batteryVisible: root.battery !== null && root.battery.isLaptopBattery === true
    readonly property int batteryPercent: root.battery
        ? Math.max(0, Math.min(100, Math.round(Number(root.battery.percentage) || 0)))
        : 0
    readonly property bool batteryCharging: root.battery !== null
        && (root.battery.state === UPowerDeviceState.Charging || root.battery.state === UPowerDeviceState.FullyCharged)
    // 0 = normal, 1 = baixa (<=30%), 2 = crítica (<=15%)
    readonly property int batteryLevel: root.batteryPercent <= 15 ? 2 : (root.batteryPercent <= 30 ? 1 : 0)
}
