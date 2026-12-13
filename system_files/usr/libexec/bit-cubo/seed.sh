#!/bin/bash
# Bit Cubo OS — seed por usuário (oneshot, antes do Umbriel/Noctalia).
# Só cria o que falta; NUNCA sobrescreve personalização do usuário.
set -euo pipefail
cfg="${XDG_CONFIG_HOME:-$HOME/.config}"

# Palettes da casa (light+dark) pro Noctalia (source=custom lê só do config dir do usuário)
mkdir -p "$cfg/noctalia/palettes"
for p in /usr/share/bit-cubo/palettes/*.json; do
  b=$(basename "$p")
  [ -e "$cfg/noctalia/palettes/$b" ] || cp "$p" "$cfg/noctalia/palettes/$b"
done

# Stub de config do Umbriel: puxa os defaults system-wide + cores dinâmicas do
# Noctalia (template umbriel escreve noctalia.toml a cada troca de tema/modo).
if [ ! -e "$cfg/umbriel/config.toml" ]; then
  mkdir -p "$cfg/umbriel"
  cat > "$cfg/umbriel/config.toml" <<EOF
# Bit Cubo OS — defaults system-wide + theming dinâmico do Noctalia.
[include]
files = ["/etc/xdg/umbriel/config.toml"]

[include.optional]
# Relativo (resolve no dir deste config) — mesma forma que o template oficial
# umbriel do Noctalia usa, pra ele reconhecer e não duplicar a entrada.
files = ["noctalia.toml"]
EOF
fi

# GTK defaults (dark) se ausentes; o hook de modo do Noctalia ajusta depois.
for v in 3.0 4.0; do
  d="$cfg/gtk-$v"
  mkdir -p "$d"
  if [ ! -e "$d/settings.ini" ] && [ -e "/etc/gtk-$v/settings.ini" ]; then
    cp "/etc/gtk-$v/settings.ini" "$d/settings.ini"
  fi
done