import QtQuick
import Quickshell

// Bit Cubo Shell — PoC Fase 0: barra/abas/tema/vidro sobre niri.
ShellRoot {
    id: root

    Theme {
        id: theme
        dark: Quickshell.env("BITCUBO_SHELL_LIGHT") !== "1"
    }

    Niri {
        id: niri
    }

    Background {
        theme: theme
    }

    Bar {
        theme: theme
        niri: niri
    }
}
