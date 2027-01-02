// GERADO por scripts/generate.py a partir de icons/icons.json.
// NÃO EDITE À MÃO: altere os tokens e rode o gerador.

.pragma library

var icons = {
    "add": { "regular": "add.svg", "filled": "add.svg" },
    "apps": { "regular": "apps.svg", "filled": "apps-filled.svg" },
    "battery": { "regular": "battery.svg", "filled": "battery.svg" },
    "battery-0": { "regular": "battery-0.svg", "filled": "battery-0.svg" },
    "battery-1": { "regular": "battery-1.svg", "filled": "battery-1.svg" },
    "battery-2": { "regular": "battery-2.svg", "filled": "battery-2.svg" },
    "battery-3": { "regular": "battery-3.svg", "filled": "battery-3.svg" },
    "battery-4": { "regular": "battery-4.svg", "filled": "battery-4.svg" },
    "battery-5": { "regular": "battery-5.svg", "filled": "battery-5.svg" },
    "battery-6": { "regular": "battery-6.svg", "filled": "battery-6.svg" },
    "battery-7": { "regular": "battery-7.svg", "filled": "battery-7.svg" },
    "battery-8": { "regular": "battery-8.svg", "filled": "battery-8.svg" },
    "battery-9": { "regular": "battery-9.svg", "filled": "battery-9.svg" },
    "battery-10": { "regular": "battery-10.svg", "filled": "battery-10.svg" },
    "bell": { "regular": "bell.svg", "filled": "bell-filled.svg" },
    "bluetooth": { "regular": "bluetooth.svg", "filled": "bluetooth.svg" },
    "brightness": { "regular": "brightness.svg", "filled": "brightness.svg" },
    "check": { "regular": "check.svg", "filled": "check.svg" },
    "chevron-down": { "regular": "chevron-down.svg", "filled": "chevron-down.svg" },
    "close": { "regular": "close.svg", "filled": "close.svg" },
    "column": { "regular": "column.svg", "filled": "column.svg" },
    "folder": { "regular": "folder.svg", "filled": "folder-filled.svg" },
    "globe": { "regular": "globe.svg", "filled": "globe.svg" },
    "lock": { "regular": "lock.svg", "filled": "lock.svg" },
    "maximize": { "regular": "maximize.svg", "filled": "maximize.svg" },
    "more": { "regular": "more.svg", "filled": "more.svg" },
    "moon": { "regular": "moon.svg", "filled": "moon.svg" },
    "pin": { "regular": "pin.svg", "filled": "pin-filled.svg" },
    "pin-off": { "regular": "pin-off.svg", "filled": "pin-off.svg" },
    "power": { "regular": "power.svg", "filled": "power.svg" },
    "restore": { "regular": "restore.svg", "filled": "restore.svg" },
    "search": { "regular": "search.svg", "filled": "search-filled.svg" },
    "settings": { "regular": "settings.svg", "filled": "settings-filled.svg" },
    "speaker": { "regular": "speaker.svg", "filled": "speaker.svg" },
    "sun": { "regular": "sun.svg", "filled": "sun.svg" },
    "sync": { "regular": "sync.svg", "filled": "sync.svg" },
    "terminal": { "regular": "terminal.svg", "filled": "terminal.svg" },
    "wifi": { "regular": "wifi.svg", "filled": "wifi.svg" },
    "wifi-4": { "regular": "wifi-4.svg", "filled": "wifi-4.svg" },
    "wifi-3": { "regular": "wifi-3.svg", "filled": "wifi-3.svg" },
    "wifi-2": { "regular": "wifi-2.svg", "filled": "wifi-2.svg" },
    "wifi-1": { "regular": "wifi-1.svg", "filled": "wifi-1.svg" },
    "window-new": { "regular": "window-new.svg", "filled": "window-new.svg" },
    "expand": { "regular": "expand.svg", "filled": "expand.svg" },
    "fullscreen": { "regular": "fullscreen.svg", "filled": "fullscreen.svg" },
    "window": { "regular": "window.svg", "filled": "window.svg" },
    "bell-off": { "regular": "bell-off.svg", "filled": "bell-off.svg" },
    "delete": { "regular": "delete.svg", "filled": "delete.svg" },
    "options": { "regular": "options.svg", "filled": "options.svg" },
    "wifi-off": { "regular": "wifi-off.svg", "filled": "wifi-off.svg" },
    "bluetooth-off": { "regular": "bluetooth-off.svg", "filled": "bluetooth-off.svg" },
    "speaker-mute": { "regular": "speaker-mute.svg", "filled": "speaker-mute.svg" },
    "battery-charge": { "regular": "battery-charge.svg", "filled": "battery-charge.svg" },
    "keyboard": { "regular": "keyboard.svg", "filled": "keyboard.svg" },
    "info": { "regular": "info.svg", "filled": "info.svg" },
    "speaker-0": { "regular": "speaker-0.svg", "filled": "speaker-0.svg" },
    "speaker-1": { "regular": "speaker-1.svg", "filled": "speaker-1.svg" },
    "cable": { "regular": "cable.svg", "filled": "cable.svg" },
    "display": { "regular": "display.svg", "filled": "display.svg" },
    "logout": { "regular": "logout.svg", "filled": "logout.svg" },
    "restart": { "regular": "restart.svg", "filled": "restart.svg" },
    "sleep": { "regular": "sleep.svg", "filled": "sleep.svg" },
    "mic": { "regular": "mic.svg", "filled": "mic.svg" },
    "mic-mute": { "regular": "mic-mute.svg", "filled": "mic-mute.svg" },
    "eye": { "regular": "eye.svg", "filled": "eye-filled.svg" },
    "image": { "regular": "image.svg", "filled": "image-filled.svg" },
    "clipboard": { "regular": "clipboard.svg", "filled": "clipboard-filled.svg" },
    "copy": { "regular": "copy.svg", "filled": "copy.svg" },
};

function resolve(name, variant, baseDir) {
    var key = String(name || "");
    var entry = icons[key];
    if (!entry) {
        // aceita nome de arquivo direto (ex.: "custom.svg") para Bit Cubo Icons
        if (key.length === 0) return "";
        return baseDir + (key.indexOf(".svg") >= 0 ? key : key + ".svg");
    }
    var file = (variant === "filled") ? entry.filled : entry.regular;
    return baseDir + file;
}

function has(name) { return !!icons[String(name || "")]; }
