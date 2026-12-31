import QtQuick
import QtQml
import Quickshell
import "bitcubo-ui"
import "bitcubo-shell"

// Bit Cubo Shell — Fase 2: barra/abas/tema/vidro + config persistente e i18n.
// Tema, idioma e reduceMotion vêm de Config (settings.json) e podem ser
// alterados ao vivo via `bitcubo-shell` (watchChanges). Variáveis de ambiente
// BITCUBO_SHELL_LIGHT / BITCUBO_SHELL_REDUCE_MOTION seguem como override de dev.
ShellRoot {
    id: root

    readonly property string envLight: Quickshell.env("BITCUBO_SHELL_LIGHT") || ""
    readonly property string envReduce: Quickshell.env("BITCUBO_SHELL_REDUCE_MOTION") || ""

    readonly property bool darkValue: {
        if (root.envLight === "1")
            return false;
        if (root.envLight === "0")
            return true;
        return Config.theme !== "light";
    }

    readonly property bool reduceValue: {
        if (root.envReduce === "1")
            return true;
        if (root.envReduce === "0")
            return false;
        return Config.reduceMotion;
    }

    readonly property string resolvedLocale: {
        if (Config.language === "pt_BR" || Config.language === "en_US")
            return Config.language;
        var raw = Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || "";
        var loc = raw.length > 0 ? raw : Qt.locale().name;
        return loc.toLowerCase().indexOf("pt") === 0 ? "pt_BR" : "en_US";
    }

    Binding { target: Theme; property: "dark"; value: root.darkValue }
    Binding { target: Theme; property: "reduceMotion"; value: root.reduceValue }
    Binding { target: I18n; property: "locale"; value: root.resolvedLocale }

    Component.onCompleted: {
        var scale = Number(Quickshell.env("BITCUBO_MOTION_SCALE"));
        Theme.motionScale = (isFinite(scale) && scale > 0) ? scale : 1.0;
    }

    Niri {
        id: niri
        reservedTop: Theme.barHeight
        wideColumnPercent: Config.wideColumnPercent
        defaultColumnPercent: Theme.defaultColumnPercent
    }

    Background {}

    Bar {
        niri: niri
    }
}
