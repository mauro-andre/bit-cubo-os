import QtQuick
import Quickshell
import "bitcubo-ui"
import "bitcubo-shell"

// Bit Cubo Shell — entrada da config Quickshell (raiz: bitcubo-desktop/).
// Fase 0/1: barra/abas/tema/vidro sobre niri.
// O tema inicial vem do ambiente (BITCUBO_SHELL_LIGHT=1 para claro);
// a configuração persistente do shell entra na Fase 2.
ShellRoot {
    id: root

    Component.onCompleted: {
        Theme.dark = Quickshell.env("BITCUBO_SHELL_LIGHT") !== "1";
        Theme.reduceMotion = Quickshell.env("BITCUBO_SHELL_REDUCE_MOTION") === "1";
        var scale = Number(Quickshell.env("BITCUBO_MOTION_SCALE"));
        Theme.motionScale = (isFinite(scale) && scale > 0) ? scale : 1.0;
    }

    Niri {
        id: niri
        reservedTop: Theme.barHeight
        wideColumnPercent: Theme.wideColumnPercent
        defaultColumnPercent: Theme.defaultColumnPercent
    }

    Background {}

    Bar {
        niri: niri
    }
}
