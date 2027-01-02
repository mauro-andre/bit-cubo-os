#!/bin/bash
# Bit Cubo OS — seed por usuário (oneshot, antes do niri/DMS).
# Só cria o que falta; NUNCA sobrescreve personalização do usuário.
set -euo pipefail
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
state="${XDG_STATE_HOME:-$HOME/.local/state}"
share="${BITCUBO_SHARE:-/usr/share/bit-cubo}"
libexec="${BITCUBO_LIBEXEC:-/usr/libexec/bit-cubo}"

# oo7/keyring: repara placeholder vazio de migração antiga (feita sem pam_oo7)
# antes do oo7-daemon subir; com pam_oo7 o v0 é migrado de verdade no login.
keyring_repair="$libexec/oo7-keyring-repair"
if [ -x "$keyring_repair" ]; then
  "$keyring_repair" || true
fi

# niri + fragmentos: se existir config antiga (sem os includes da marca),
# guarda backup e instala a árvore da marca; config já migrada não é sobrescrita.
niri_cfg="$cfg/niri/config.kdl"
if [ -e "$niri_cfg" ] && ! grep -qsE 'include.*"(dms|bitcubo)/colors\.kdl"' "$niri_cfg"; then
  backup="$cfg/niri.pre-bitcubo"
  rm -rf "$backup"
  mv "$cfg/niri" "$backup"
  echo "bit-cubo seed: config niri antiga movida para $backup"
fi
if [ ! -e "$niri_cfg" ]; then
  mkdir -p "$cfg/niri"
  cp -a "$share/niri/." "$cfg/niri/"
fi
# Migração única dos fragmentos dms/ -> bitcubo/ (preserva edições do usuário,
# limpa binds que chamam o binário dms e guarda backup datado).
if grep -qsE 'include.*"dms/' "$niri_cfg"; then
  stamp="$(date +%Y%m%d-%H%M%S)"
  backup="$cfg/niri.pre-bitcubo-migracao-$stamp"
  cp -a "$cfg/niri" "$backup"
  mkdir -p "$cfg/niri/bitcubo"
  if [ -d "$cfg/niri/dms" ]; then
    cp -a "$cfg/niri/dms/." "$cfg/niri/bitcubo/"
  fi
  for f in "$share/niri/bitcubo/"*.kdl; do
    [ -e "$f" ] || continue
    bn="$(basename "$f")"
    [ -e "$cfg/niri/bitcubo/$bn" ] || cp "$f" "$cfg/niri/bitcubo/$bn"
  done
  sed -i -E 's#(include[^"]*)"dms/#\1"bitcubo/#' "$niri_cfg"
  if [ -x "$libexec/niri-binds-cleanup" ]; then
    "$libexec/niri-binds-cleanup" "$cfg/niri/bitcubo/binds.kdl" || true
  fi
  echo "bit-cubo seed: niri migrado dms/ -> bitcubo/ (backup em $backup)"
fi
# Layout de teclado no niri: em instalação/rebase nova (sem xkb no input.kdl)
# usa o layout primário do KDE (~/.config/kxkbrcfgrc) ou do locale (pt -> br) e
# deixa o outro como secundário, com Alt+Shift para alternar.
kbd_marker="$state/bit-cubo-keyboard-layout"
if [ ! -e "$kbd_marker" ]; then
  inf="$cfg/niri/bitcubo/input.kdl"
  if [ -f "$inf" ] && ! grep -qs 'xkb' "$inf" && command -v python3 >/dev/null 2>&1; then
    primary=""
    if [ -f "$cfg/kxkbrcfgrc" ]; then
      primary="$(sed -n 's/^[[:space:]]*LayoutList=//p' "$cfg/kxkbrcfgrc" | head -n1 | cut -d, -f1 | tr -d '[:space:]')"
    fi
    if [ -z "$primary" ]; then
      loc="${LANG:-}"
      [ -n "$loc" ] || loc="$(sed -n 's/^LANG=//p' /etc/locale.conf 2>/dev/null | head -n1 | tr -d '\"')"
      case "$loc" in
        pt*) primary="br" ;;
        *) primary="us" ;;
      esac
    fi
    layouts="us,br"
    [ "$primary" = "br" ] && layouts="br,us"
    python3 - "$inf" "$layouts" <<'PY' || true
import sys
from pathlib import Path
p = Path(sys.argv[1])
s = p.read_text(encoding="utf-8")
if "xkb" in s:
    sys.exit(0)
block = (
    "    keyboard {\n"
    "        xkb {\n"
    f'            layout "{sys.argv[2]}"\n'
    '            options "grp:alt_shift_toggle"\n'
    "        }\n"
    "    }\n"
)
marker = "input {\n"
idx = s.find(marker)
if idx < 0:
    s = "input {\n" + block + "}\n" + s
else:
    at = idx + len(marker)
    s = s[:at] + block + s[at:]
p.write_text(s, encoding="utf-8")
PY
  fi
  mkdir -p "$state"
  : > "$kbd_marker"
fi

# Binds essenciais de mídia/brilho/touchpad: a migração DMS->bitcubo antiga
# removia blocos que chamavam "dms" sem equivalente no REPL do cleanup; garante
# esses atalhos (uma vez) copiando os blocos canônicos se a tecla não existir.
media_marker="$state/bit-cubo-binds-media"
if [ ! -e "$media_marker" ]; then
  uf="$cfg/niri/bitcubo/binds.kdl"
  sf="$share/niri/bitcubo/binds.kdl"
  if [ -f "$uf" ] && [ -f "$sf" ] && command -v python3 >/dev/null 2>&1; then
    python3 - "$uf" "$sf" <<'PY' || true
import re, sys
from pathlib import Path

user_path, sys_path = Path(sys.argv[1]), Path(sys.argv[2])
wanted = [
    "XF86AudioRaiseVolume", "XF86AudioLowerVolume", "XF86AudioMute",
    "XF86AudioMicMute", "XF86AudioPause", "XF86AudioPlay",
    "XF86AudioPrev", "XF86AudioNext", "XF86AudioStop",
    "Ctrl+XF86AudioRaiseVolume", "Ctrl+XF86AudioLowerVolume",
    "XF86MonBrightnessUp", "XF86MonBrightnessDown",
    "XF86KbdBrightnessUp", "XF86KbdBrightnessDown",
    "XF86KbdLightOnOff", "XF86TouchpadToggle",
]

def parse_blocks(text):
    lines = text.splitlines()
    blocks = {}
    in_binds = False
    i = 0
    while i < len(lines):
        line = lines[i]
        if not in_binds:
            if line.strip() == "binds {":
                in_binds = True
            i += 1
            continue
        if line.startswith("}"):
            break
        stripped = line.strip()
        if not stripped or stripped.startswith("//"):
            i += 1
            continue
        if "{" in line and line.startswith("    ") and not line.startswith("        "):
            block = [line]
            depth = line.count("{") - line.count("}")
            j = i + 1
            while depth > 0 and j < len(lines):
                block.append(lines[j])
                depth += lines[j].count("{") - lines[j].count("}")
                j += 1
            key = stripped.split()[0]
            blocks[key] = "\n".join(block)
            i = j
            continue
        i += 1
    return blocks

user_text = user_path.read_text(encoding="utf-8", errors="replace")
sys_blocks = parse_blocks(sys_path.read_text(encoding="utf-8", errors="replace"))
missing = []
for key in wanted:
    if re.search(r'^\s*' + re.escape(key) + r'(?=\s|\{)', user_text, re.M):
        continue
    blk = sys_blocks.get(key)
    if blk:
        missing.append(blk)
if missing:
    lines = user_text.splitlines()
    start = None
    for i, line in enumerate(lines):
        if line.strip() == "binds {":
            start = i
            break
    if start is not None:
        depth = 0
        close_idx = None
        for i in range(start, len(lines)):
            depth += lines[i].count("{") - lines[i].count("}")
            if depth <= 0:
                close_idx = i
                break
        if close_idx is not None:
            block_lines = []
            for blk in missing:
                block_lines.extend(blk.splitlines())
            lines[close_idx:close_idx] = block_lines
            user_path.write_text("\n".join(lines).rstrip("\n") + "\n", encoding="utf-8")
PY
  fi
  mkdir -p "$state"
  : > "$media_marker"
fi

# Binds novos do clipboard/color picker em configs existentes: adiciona só as
# teclas ausentes, uma única vez (respeita binds/remoções do usuário depois).
binds_marker="$state/bit-cubo-binds-clipboard-color"
if [ ! -e "$binds_marker" ]; then
  bf="$cfg/niri/bitcubo/binds.kdl"
  if [ -f "$bf" ] && command -v python3 >/dev/null 2>&1; then
    python3 - "$bf" <<'PY' || true
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
s = p.read_text(encoding="utf-8", errors="replace")
adds = [
    ("Mod+V", '    Mod+V hotkey-overlay-title="Clipboard History" {\n'
              '        spawn "bitcubo-shell" "clipboard" "toggle";\n'
              '    }\n'),
    ("Mod+Shift+C", '    Mod+Shift+C hotkey-overlay-title="Color Picker" {\n'
                    '        spawn "bitcubo-shell" "color-pick";\n'
                    '    }\n'),
]
missing = [block for key, block in adds
           if not re.search(r'^\s*' + re.escape(key) + r'(\s|$|\{)', s, re.M)]
if missing:
    idx = s.find('binds {')
    if idx >= 0:
        nl = s.find('\n', idx)
        at = (nl + 1) if nl >= 0 else idx + len('binds {')
        s = s[:at] + ''.join(missing) + s[at:]
        p.write_text(s, encoding="utf-8")
PY
  fi
  mkdir -p "$state"
  : > "$binds_marker"
fi

# Binds essenciais do Bit Cubo Shell: a migração DMS->bitcubo antiga removia
# blocos que chamavam "dms" (launcher, control center, settings, lock...) sem
# equivalente no REPL do cleanup. Restaura só as teclas ausentes, uma vez,
# sem sobrescrever binds personalizados definidos em qualquer fragmento niri.
ess_marker="$state/bit-cubo-binds-essentials"
if [ ! -e "$ess_marker" ]; then
  uf="$cfg/niri/bitcubo/binds.kdl"
  sf="$share/niri/bitcubo/binds.kdl"
  if [ -f "$uf" ] && [ -f "$sf" ] && command -v python3 >/dev/null 2>&1; then
    python3 - "$uf" "$sf" "$cfg/niri" <<'PY' || true
import re, sys
from pathlib import Path

user_path, sys_path, niri_dir = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
wanted = [
    "Mod+Space", "Mod+X", "Mod+A", "Mod+Comma", "Mod+Ctrl+N",
    "Mod+Alt+L", "Mod+Alt+I", "Mod+Shift+Slash", "Mod+V",
    "Mod+Shift+C", "Mod+Y",
]

def parse_blocks(text):
    lines = text.splitlines()
    blocks = {}
    in_binds = False
    i = 0
    while i < len(lines):
        line = lines[i]
        if not in_binds:
            if line.strip() == "binds {":
                in_binds = True
            i += 1
            continue
        if line.startswith("}"):
            break
        stripped = line.strip()
        if not stripped or stripped.startswith("//"):
            i += 1
            continue
        if "{" in line and line.startswith("    ") and not line.startswith("        "):
            block = [line]
            depth = line.count("{") - line.count("}")
            j = i + 1
            while depth > 0 and j < len(lines):
                block.append(lines[j])
                depth += lines[j].count("{") - lines[j].count("}")
                j += 1
            key = stripped.split()[0]
            blocks[key] = "\n".join(block)
            i = j
            continue
        i += 1
    return blocks

user_text = user_path.read_text(encoding="utf-8", errors="replace")
sys_blocks = parse_blocks(sys_path.read_text(encoding="utf-8", errors="replace"))
# Considera binds do usuário em qualquer .kdl da árvore niri (config principal e
# outros fragmentos) para não duplicar uma tecla personalizada.
other_texts = [user_text]
try:
    for path in sorted(niri_dir.rglob("*.kdl")):
        try:
            if path.resolve() == user_path.resolve():
                continue
            other_texts.append(path.read_text(encoding="utf-8", errors="replace"))
        except OSError:
            pass
except OSError:
    pass
all_text = "\n".join(other_texts)
missing = []
for key in wanted:
    if re.search(r'^\s*' + re.escape(key) + r'(?=\s|\{|$)', all_text, re.M):
        continue
    blk = sys_blocks.get(key)
    if blk:
        missing.append(blk)
if missing:
    lines = user_text.splitlines()
    start = None
    for i, line in enumerate(lines):
        if line.strip() == "binds {":
            start = i
            break
    if start is not None:
        depth = 0
        close_idx = None
        for i in range(start, len(lines)):
            depth += lines[i].count("{") - lines[i].count("}")
            if depth <= 0:
                close_idx = i
                break
        if close_idx is not None:
            block_lines = []
            for blk in missing:
                block_lines.extend(blk.splitlines())
            lines[close_idx:close_idx] = block_lines
            user_path.write_text("\n".join(lines).rstrip("\n") + "\n", encoding="utf-8")
    else:
        block_lines = ["binds {"]
        for blk in missing:
            block_lines.extend(blk.splitlines())
        block_lines.append("}")
        user_path.write_text(user_text.rstrip("\n") + "\n\n" + "\n".join(block_lines) + "\n", encoding="utf-8")
PY
  fi
  mkdir -p "$state"
  : > "$ess_marker"
fi

# Regras do Bit Cubo Web em configs niri existentes (aditivo, não sobrescreve).
if [ ! -e "$cfg/niri/bitcubo-web.kdl" ]; then
  cp "$share/niri/bitcubo-web.kdl" "$cfg/niri/bitcubo-web.kdl"
elif grep -qs '\^bitcubo-web-browser-popup\$' "$cfg/niri/bitcubo-web.kdl"; then
  # v2: popups têm app_id único por janela; casar por prefixo.
  sed -i 's/\^bitcubo-web-browser-popup\$/^bitcubo-web-browser-popup/' "$cfg/niri/bitcubo-web.kdl"
fi
if ! grep -qs 'bitcubo-web\.kdl' "$niri_cfg"; then
  printf '\n// Bit Cubo Web — popups/OAuth flutuando.\ninclude optional=true "bitcubo-web.kdl"\n' >> "$niri_cfg"
fi

# DMS: drop-in da marca em config.d (precedência sobre settings.json; a UI do DMS
# passa a editar esse arquivo quando o usuário muda os ajustes).
mkdir -p "$cfg/dms/config.d"
if [ ! -e "$cfg/dms/config.d/00-bitcubo.json" ]; then
  cp "$share/dms/config.d/00-bitcubo.json" "$cfg/dms/config.d/00-bitcubo.json"
fi
# Primeiro login da casa: sem wizard "What's New" do DMS (tudo já vem baked).
[ -e "$cfg/dms/.firstlaunch" ] || : > "$cfg/dms/.firstlaunch"
[ -e "$cfg/dms/.changelog-2.2" ] || printf '2.2\n' > "$cfg/dms/.changelog-2.2"

# Bit Cubo Tray/Launcher: substitui os widgets systemTray/launcherButton do DMS no
# barConfig existente (uma vez), preservando o restante da configuração do usuário.
tray_marker="$state/bit-cubo-tray-plugin"
if [ ! -e "$tray_marker" ]; then
  bar_cfg="$cfg/dms/config.d/00-bitcubo.json"
  if [ -f "$bar_cfg" ] && grep -qsE '"(systemTray|launcherButton)"' "$bar_cfg"; then
    tmp="$(mktemp)"
    if jq 'walk(if type == "array" then map(if . == "systemTray" then "bitcuboTray" elif . == "launcherButton" then "bitcuboLauncher" else . end) else . end)' "$bar_cfg" > "$tmp" 2>/dev/null; then
      mv "$tmp" "$bar_cfg"
    else
      rm -f "$tmp"
    fi
  fi
  mkdir -p "$state"
  : > "$tray_marker"
fi

# Plugin settings: habilita os plugins da casa sem apagar escolhas do usuário.
ps="$cfg/dms/plugin_settings.json"
if [ ! -e "$ps" ]; then
  cp "$share/dms/plugin-settings-defaults.json" "$ps"
else
  tmp="$(mktemp)"
  jq --slurpfile defaults "$share/dms/plugin-settings-defaults.json" '
    . as $cur
    | reduce ($defaults[0] | keys[]) as $id (.;
        .[$id] = (($defaults[0][$id] + ($cur[$id] // {})))
      )
  ' "$ps" > "$tmp"
  mv "$tmp" "$ps"
fi
# plugin bitcuboWindows foi removido (duplo clique agora é maximize app nativo)
tmp="$(mktemp)"
jq 'del(.bitcuboWindows)' "$ps" > "$tmp" && mv "$tmp" "$ps"

# bitcuboTabs: troca a taskbar DMS pelo chrome de abas (uma vez, com backup).
# Move workspace dots para dentro do plugin, tira o clock do centro e coloca-o
# à direita junto aos demais; preserva widgets extras e escolhas de aparência.
tabs_marker="$state/bit-cubo-tabs-plugin"
if [ ! -e "$tabs_marker" ]; then
  bar_cfg="$cfg/dms/config.d/00-bitcubo.json"
  if [ -f "$bar_cfg" ]; then
    cp -a "$bar_cfg" "$bar_cfg.pre-bitcubotabs.bak"
    tmp="$(mktemp)"
    if jq '
      def isWidget($id): . == $id or (type == "object" and .id == $id);
      .barConfigs |= map(
        (if ((.leftWidgets // []) | map(isWidget("bitcuboTasks") or isWidget("workspaceSwitcher")) | any)
         then
           .leftWidgets = (
             (if ((.leftWidgets // []) | map(isWidget("bitcuboLauncher")) | any) then ["bitcuboLauncher"] else [] end)
             + ((.leftWidgets // []) | map(select((isWidget("bitcuboLauncher") or isWidget("bitcuboTasks") or isWidget("workspaceSwitcher") or isWidget("bitcuboTabs")) | not)))
             + [{"id":"bitcuboTabs","enabled":true}]
           )
         else . end)
        | (if ((.centerWidgets // []) | map(isWidget("clock")) | any)
           then
             .centerWidgets = ((.centerWidgets // []) | map(select(isWidget("clock") | not)))
             | .rightWidgets = (
                 (if ((.rightWidgets // []) | map(isWidget("clock")) | any) then [] else ["clock"] end)
                 + ((.rightWidgets // []) | map(select(isWidget("clock") | not)))
               )
           else . end)
        | (if (.barLengthPercent == 80 or .barLengthPercent == null) then .barLengthPercent = 100 else . end)
        | (if (.attachToScreenEdge == false or .attachToScreenEdge == null) then .attachToScreenEdge = true else . end)
        | (if (.barInsetPadding == 4 or .barInsetPadding == -1 or .barInsetPadding == null) then .barInsetPadding = 0 else . end)
      )
    ' "$bar_cfg" > "$tmp" 2>/dev/null; then
      mv "$tmp" "$bar_cfg"
    else
      rm -f "$tmp"
    fi
  fi
  mkdir -p "$state"
  : > "$tabs_marker"
fi

# Navegador padrão nativo: instalações antigas (Kinoite) apontavam para o Chromium
# Flatpak (`org.chromium.Chromium.desktop`) ou para o desktop file legado do Fedora.
mime="$cfg/mimeapps.list"
if [ -f "$mime" ] && grep -qE 'org\.chromium\.Chromium\.desktop|fedora-chromium-browser\.desktop' "$mime"; then
  sed -i -E 's/org\.chromium\.Chromium\.desktop/chromium-browser.desktop/g; s/fedora-chromium-browser\.desktop/chromium-browser.desktop/g' "$mime"
fi
# Ícones de web apps do Bit Cubo Web: atualiza em background ícones antigos
# de baixa resolução a partir dos ícones em alta resolução publicados pelo site.
web_icons="$libexec/web-icons-refresh"
if [ -x "$web_icons" ] && command -v bitcubo-web >/dev/null 2>&1; then
  if apps="$(bitcubo-web apps --json 2>/dev/null)" && [ -n "$apps" ] && [ "$apps" != "[]" ]; then
    if command -v systemd-run >/dev/null 2>&1; then
      env_args=()
      [ -n "${XDG_DATA_HOME:-}" ] && env_args+=(--setenv="XDG_DATA_HOME=$XDG_DATA_HOME")
      [ -n "${BITCUBO_WEB_DATA_DIR:-}" ] && env_args+=(--setenv="BITCUBO_WEB_DATA_DIR=$BITCUBO_WEB_DATA_DIR")
      systemd-run --user --quiet --collect --unit=bit-cubo-web-icons "${env_args[@]}" "$web_icons" >/dev/null 2>&1 \
        || (setsid "$web_icons" >/dev/null 2>&1 < /dev/null &)
    else
      (setsid "$web_icons" >/dev/null 2>&1 < /dev/null &)
    fi
  fi
fi

# Migração única do navegador padrão herdado do Chromium para o Bit Cubo Web.
web_marker="$state/bit-cubo-web-default"
if [ ! -e "$web_marker" ]; then
  mkdir -p "$state"
  if [ -f "$mime" ]; then
    sed -i -E '/^(x-scheme-handler\/(http|https|about|unknown)|text\/html|application\/xhtml\+xml)=/ s/(^|=)chromium-browser\.desktop/\1bitcubo-web.desktop/g' "$mime"
  fi
  : > "$web_marker"
fi

# Estado da sessão DMS legado (greeter/rollback): wallpaper por modo, tema e cores.
mkdir -p "$state/dms"
if [ ! -e "$state/dms/session.json" ]; then
  cp "$share/dms/session.json" "$state/dms/session.json"
fi
cache="${XDG_CACHE_HOME:-$HOME/.cache}"
if [ ! -e "$cache/dms/dms-colors.json" ] && [ -f "$share/shell/dms-colors.json" ]; then
  mkdir -p "$cache/dms"
  cp "$share/shell/dms-colors.json" "$cache/dms/dms-colors.json"
fi

# Locales de todos os Flatpaks do usuário: en + pt ("pt" cobre pt_BR no
# subpath da extensão Locale). Só define se o usuário ainda não escolheu.
flatpak_langs="$(flatpak config --user --get languages 2>/dev/null || true)"
if [ -z "$flatpak_langs" ] || [ "$flatpak_langs" = "*unset*" ]; then
  flatpak config --user --set languages "en;pt" || true
fi

# GTK defaults (dark) se ausentes; o DMS aplica o tema da marca no login.
for v in 3.0 4.0; do
  d="$cfg/gtk-$v"
  mkdir -p "$d"
  if [ ! -e "$d/settings.ini" ] && [ -e "/etc/gtk-$v/settings.ini" ]; then
    cp "/etc/gtk-$v/settings.ini" "$d/settings.ini"
  fi
done

# DMS GTK theming: equivalente one-time ao "Apply GTK colors" da UI do DMS
# (cópia user-writable do adw-gtk3 + import no gtk-4.0/gtk.css + gtk-theme inicial).
# Sem isso o DMS não reivindica o gtk-theme e o modo light/dark não chega nos apps GTK.
themes="$HOME/.local/share/themes"
for v in adw-gtk3 adw-gtk3-dark; do
  src="/usr/share/themes/$v"
  dest="$themes/$v"
  if [ -d "$src/gtk-3.0" ] && [ ! -d "$dest/gtk-3.0" ]; then
    mkdir -p "$dest"
    cp -RL "$src/." "$dest/"
    chmod -R u+w "$dest"
    printf 'src=%s\nsha256=%s\n' "$src" \
      "$(sha256sum "$src/gtk-3.0/gtk.css" | cut -d' ' -f1)" > "$dest/.dms-copy"
  fi
done
mkdir -p "$cfg/gtk-4.0"
if [ ! -f "$cfg/gtk-4.0/gtk.css" ] || ! grep -qs 'dank-colors\.css' "$cfg/gtk-4.0/gtk.css"; then
  if [ -s "$cfg/gtk-4.0/gtk.css" ]; then
    sed -i '1i @import url("dank-colors.css");' "$cfg/gtk-4.0/gtk.css"
  else
    printf '@import url("dank-colors.css");\n' > "$cfg/gtk-4.0/gtk.css"
  fi
fi
# O guard do DMS só gerencia gtk-theme quando o atual é adw-gtk3/adw-gtk3-dark.
cur_gtk=""
if command -v dconf >/dev/null 2>&1; then
  cur_gtk="$(dconf read /org/gnome/desktop/interface/gtk-theme 2>/dev/null || true)"
fi
if [ -z "$cur_gtk" ] && command -v gsettings >/dev/null 2>&1; then
  cur_gtk="$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null || true)"
fi
case "$cur_gtk" in
  *adw-gtk3*) ;;
  *)
    if command -v dconf >/dev/null 2>&1; then
      dconf write /org/gnome/desktop/interface/gtk-theme "'adw-gtk3-dark'" 2>/dev/null || true
    fi
    ;;
esac

# Terminal: tema inicial do kitty (o plugin bitcuboTerminal sincroniza dark/light).
mkdir -p "$cfg/kitty"
if [ ! -e "$cfg/kitty/bit-cubo-theme.conf" ]; then
  cp "$share/kitty/bit-cubo-dark.conf" "$cfg/kitty/bit-cubo-theme.conf"
fi

# Starship: config padrão da marca só se o usuário ainda não tiver a sua.
if [ ! -e "$cfg/starship.toml" ] && [ -f "$share/starship/starship.toml" ]; then
  cp "$share/starship/starship.toml" "$cfg/starship.toml"
fi

# VSCodium: temas Bit Cubo (extensão built-in em /usr/share/codium/resources/app/extensions)
# seguem o claro/escuro do sistema; settings padrão só se o usuário ainda não tiver.
mkdir -p "$cfg/VSCodium/User"
if [ ! -e "$cfg/VSCodium/User/settings.json" ] && [ -f "$share/vscodium/settings.json" ]; then
  cp "$share/vscodium/settings.json" "$cfg/VSCodium/User/settings.json"
fi

# Bash interativo: Starship + zoxide + fzf + bash-completion (sem tocar nos comandos originais).
if [ -d "$HOME" ]; then
  if [ ! -e "$HOME/.bashrc" ]; then
    if [ -f /etc/skel/.bashrc ]; then
      cp /etc/skel/.bashrc "$HOME/.bashrc"
    else
      : > "$HOME/.bashrc"
    fi
  fi
  if ! grep -qs 'bit-cubo shell extras' "$HOME/.bashrc"; then
    cat >> "$HOME/.bashrc" <<'EOF'

# >>> bit-cubo shell extras >>>
[ -r /etc/profile.d/bit-cubo-shell.sh ] && . /etc/profile.d/bit-cubo-shell.sh
# <<< bit-cubo shell extras <<<
EOF
  fi
fi
