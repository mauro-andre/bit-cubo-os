#!/usr/bin/env bash
# SOMENTE VM de teste: auto-login (initial_session do greetd) pra subir niri+DMS
# sem interação gráfica. Não faz parte da imagem entregue.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/vm-ssh.sh 'cat > /tmp/bitcubo-autologin.sh' <<'EOF'
set -e
if ! grep -q initial_session /etc/greetd/config.toml; then
  cat >> /etc/greetd/config.toml <<'TOML'

[initial_session]
command = "/usr/bin/niri-session"
user = "mauro"
TOML
fi
# greetd só executa initial_session uma vez por boot (runfile em /run).
rm -f /run/greetd.run
systemctl restart greetd
EOF
scripts/vm-ssh.sh 'echo bitcubo | sudo -S bash /tmp/bitcubo-autologin.sh'
echo "greetd reiniciado com auto-login; sessão niri + DMS subindo."
