#!/bin/bash
# Bit Cubo OS — seed da marca pro Dux Greeter em /var/cache/dms-greeter.
# /var não propaga em rebase bootc; roda como oneshot de sistema antes do greetd.
set -euo pipefail
cache="/var/cache/dms-greeter"
share="/usr/share/bit-cubo/dms-greeter"

# A conta greeter vem de /usr/lib/sysusers.d/dms-greeter.conf (systemd-sysusers).
install -d -m 0750 -o greeter -g greeter "$cache"
for f in settings.json session.json; do
  dst="$cache/$f"
  if [ ! -e "$dst" ] && [ ! -L "$dst" ]; then
    install -m 0644 -o greeter -g greeter "$share/$f" "$dst"
  fi
done
# O greeter extrai a UI e escreve cache/estado nesse diretório.
chown -R greeter:greeter "$cache"
chmod 0750 "$cache"
