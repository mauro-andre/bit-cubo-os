#!/usr/bin/env python3
"""Gera Theme.qml e IconCatalog.js a partir dos tokens e do catálogo de ícones.

Uso (da raiz de bitcubo-desktop/bitcubo-ui):
    python3 scripts/generate.py

Fontes:
    tokens/bitcubo.tokens.json  -> Theme.qml
    icons/icons.json            -> icons/IconCatalog.js
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOKENS_PATH = ROOT / "tokens" / "bitcubo.tokens.json"
ICONS_PATH = ROOT / "icons" / "icons.json"
THEME_PATH = ROOT / "Theme.qml"
ICON_JS_PATH = ROOT / "icons" / "IconCatalog.js"
I18N_DIR = ROOT / "i18n"
I18N_CATALOG_PATH = I18N_DIR / "I18nCatalog.js"

HEADER = (
    "// GERADO por scripts/generate.py a partir de {src}.\n"
    "// NÃO EDITE À MÃO: altere os tokens e rode o gerador.\n"
)

RGBA_RE = re.compile(r"rgba?\(([^)]+)\)")


def color_expr(value: str) -> str:
    """Converte hex/rgba do JSON para expressão QML."""
    value = value.strip()
    m = RGBA_RE.fullmatch(value)
    if m:
        parts = [p.strip() for p in m.group(1).split(",")]
        if len(parts) == 4:
            r, g, b, a = float(parts[0]), float(parts[1]), float(parts[2]), float(parts[3])
            return f"Qt.rgba({r / 255:.6g}, {g / 255:.6g}, {b / 255:.6g}, {a:.6g})"
        if len(parts) == 3:
            r, g, b = float(parts[0]), float(parts[1]), float(parts[2])
            return f"Qt.rgb({r / 255:.6g}, {g / 255:.6g}, {b / 255:.6g})"
    if value.startswith("#"):
        return f'"{value}"'
    raise ValueError(f"cor inválida: {value!r}")


def camel(name: str) -> str:
    return name


def qml_number(value) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        return f"{value:.6g}"
    return str(value)


def qml_curve(values) -> str:
    if len(values) != 4:
        raise ValueError(f"curva Bézier precisa de 4 valores: {values!r}")
    return "[" + ", ".join(f"{float(v):.6g}" for v in values) + "]"


def generate_theme(tokens: dict) -> str:
    out = [HEADER.format(src="tokens/bitcubo.tokens.json"), "pragma Singleton\n", "import QtQuick\n", "QtObject {"]
    out.append("    id: theme\n")
    out.append("    // Tema ativo. O shell/app define no início (env, config ou IPC).")
    out.append("    property bool dark: true")
    out.append("    property bool reduceMotion: false")
    out.append("    // Escala de depuração/ajuste de motion (1 = tokens normais).")
    out.append("    property real motionScale: 1\n")
    out.append("    // ── Cores por papel ────────────────────────────────────────────────")
    dark = tokens["color"]["dark"]
    light = tokens["color"]["light"]
    dark_keys = list(dark.keys())
    light_keys = list(light.keys())
    if set(dark_keys) != set(light_keys):
        missing_light = sorted(set(dark_keys) - set(light_keys))
        missing_dark = sorted(set(light_keys) - set(dark_keys))
        raise ValueError(f"paletas divergentes: só dark={missing_dark}, só light={missing_light}")
    for key in dark_keys:
        out.append(
            f"    readonly property color {key}: dark ? {color_expr(dark[key])} : {color_expr(light[key])}"
        )

    out.append("\n    // ── Vidro ──────────────────────────────────────────────────────────")
    glass = tokens["glass"]
    for key, value in glass.items():
        prop = "glassBorderWidth" if key == "borderWidth" else key
        out.append(f"    readonly property real {prop}: {qml_number(value)}")

    out.append("\n    // ── Motion ─────────────────────────────────────────────────────────")
    motion = tokens["motion"]
    durations = motion["duration"]
    for name, value in durations.items():
        out.append(f"    readonly property int dur{name[0].upper() + name[1:]}: {int(value)}")
    for name in ("Instant", "Fast", "Base", "Medium", "Slow", "Emphasized"):
        out.append(f"    readonly property int effectiveDur{name}: reduceMotion ? 0 : Math.round(dur{name} * motionScale)")
    for name, curve in motion["easing"].items():
        out.append(f"    readonly property var curve{name[0].upper() + name[1:]}: {qml_curve(curve)}")

    out.append("\n    // ── Geometria ──────────────────────────────────────────────────────")
    for name, value in tokens["radius"].items():
        out.append(f"    readonly property int radius{name[0].upper() + name[1:]}: {int(value)}")
    for name, value in tokens["space"].items():
        out.append(f"    readonly property int space{name[0].upper() + name[1:]}: {int(value)}")

    out.append("\n    // ── Tipografia ─────────────────────────────────────────────────────")
    typ = tokens["type"]
    out.append(f'    readonly property string fontFamily: "{typ["family"]}"')
    out.append(f'    readonly property string fontFamilyFallback: "{typ["familyFallback"]}"')
    out.append(f'    readonly property string monoFamily: "{typ["mono"]}"')
    for name, value in typ["weights"].items():
        out.append(f"    readonly property int weight{name[0].upper() + name[1:]}: {int(value)}")
    weights = typ["weights"]
    for name, spec in typ["scale"].items():
        cap = name[0].upper() + name[1:]
        weight_value = weights[spec["weight"]] if isinstance(spec["weight"], str) else int(spec["weight"])
        out.append(f"    readonly property int {name}Size: {int(spec['size'])}")
        out.append(f"    readonly property int {name}LineHeight: {int(spec['lineHeight'])}")
        out.append(f"    readonly property int {name}Weight: {weight_value}")

    out.append("\n    // ── Layout ─────────────────────────────────────────────────────────")
    for name, value in tokens["layout"].items():
        out.append(f"    readonly property int {name}: {qml_number(value)}")

    out.append("\n    // ── Helpers ────────────────────────────────────────────────────────")
    out.append("    function withAlpha(c, a) {")
    out.append("        return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, a)));")
    out.append("    }")
    out.append("    function mix(a, b, t) {")
    out.append("        var k = Math.max(0, Math.min(1, t));")
    out.append("        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);")
    out.append("    }")
    out.append("    function toggleDark() { dark = !dark; }")
    out.append("    function setDark(value) { dark = !!value; }")
    out.append("}\n")
    return "\n".join(out)


def generate_icon_catalog(manifest: dict) -> str:
    lines = [
        HEADER.format(src="icons/icons.json"),
        ".pragma library",
        "",
        "var icons = {",
    ]
    for name, info in manifest["icons"].items():
        reg = info["regular"]
        filled = info.get("filled", reg)
        lines.append(f'    "{name}": {{ "regular": {json.dumps(reg)}, "filled": {json.dumps(filled)} }},')
    lines.append("};")
    lines.append("")
    lines.append("function resolve(name, variant, baseDir) {")
    lines.append("    var key = String(name || \"\");")
    lines.append("    var entry = icons[key];")
    lines.append("    if (!entry) {")
    lines.append("        // aceita nome de arquivo direto (ex.: \"custom.svg\") para Bit Cubo Icons")
    lines.append("        if (key.length === 0) return \"\";")
    lines.append("        return baseDir + (key.indexOf(\".svg\") >= 0 ? key : key + \".svg\");")
    lines.append("    }")
    lines.append("    var file = (variant === \"filled\") ? entry.filled : entry.regular;")
    lines.append("    return baseDir + file;")
    lines.append("}")
    lines.append("")
    lines.append("function has(name) { return !!icons[String(name || \"\")]; }")
    lines.append("")
    return "\n".join(lines)


def generate_i18n_catalog() -> str:
    catalogs = {}
    dates = {}
    for locale in ("en_US", "pt_BR"):
        path = I18N_DIR / f"{locale}.json"
        data = json.loads(path.read_text())
        catalogs[locale] = data.get("strings", {})
        dates[locale] = data.get("date", {})
    en_keys = set(catalogs.get("en_US", {}).keys())
    pt_keys = set(catalogs.get("pt_BR", {}).keys())
    missing_pt = sorted(en_keys - pt_keys)
    missing_en = sorted(pt_keys - en_keys)
    if missing_pt:
        print("AVISO: chaves sem pt_BR (fallback en_US):", ", ".join(missing_pt), file=sys.stderr)
    if missing_en:
        print("AVISO: chaves sem en_US (fonte):", ", ".join(missing_en), file=sys.stderr)
    body = [
        HEADER.format(src="i18n/en_US.json e i18n/pt_BR.json"),
        ".pragma library",
        "",
        "var catalogs = " + json.dumps(catalogs, indent=2, ensure_ascii=False) + ";",
        "",
        "var date = " + json.dumps(dates, indent=2, ensure_ascii=False) + ";",
        "",
    ]
    return "\n".join(body)


def main() -> int:
    tokens = json.loads(TOKENS_PATH.read_text())
    manifest = json.loads(ICONS_PATH.read_text())
    theme = generate_theme(tokens)
    catalog = generate_icon_catalog(manifest)
    i18n_catalog = generate_i18n_catalog()
    THEME_PATH.write_text(theme)
    ICON_JS_PATH.write_text(catalog)
    I18N_CATALOG_PATH.write_text(i18n_catalog)

    missing = []
    for name, info in manifest["icons"].items():
        for key in ("regular", "filled"):
            fname = info.get(key)
            if fname and not (ROOT / "icons" / fname).exists():
                missing.append(f"{name}.{key} -> {fname}")
    print(f"gerado {THEME_PATH.relative_to(ROOT)} ({len(theme.splitlines())} linhas)")
    print(f"gerado {ICON_JS_PATH.relative_to(ROOT)} ({len(manifest['icons'])} ícones)")
    print(f"gerado {I18N_CATALOG_PATH.relative_to(ROOT)} (en_US + pt_BR)")
    if missing:
        print("AVISO: ícones ausentes no manifesto:", ", ".join(missing), file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
