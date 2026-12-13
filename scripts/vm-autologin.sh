#!/usr/bin/env bash
# SOMENTE VM de teste: auto-login (initial_session do greetd) pra subir a sessão
# sem interação gráfica. Não faz parte da imagem entregue.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/vm-ssh.sh 'echo bitcubo | sudo -S bash -s' <<'EOF'
set -e
if ! grep -q initial_session /etc/greetd/config.toml; then
  cat >> /etc/greetd/config.toml <<'TOML'

[initial_session]
command = "/usr/bin/start-umbriel"
user = "mauro"
TOML
fi
systemctl restart greetd
EOF
echo "greetd reiniciado com auto-login; sessão Umbriel+Noctalia subindo."