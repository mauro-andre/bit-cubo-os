#!/usr/bin/env bash
# SOMENTE VM de teste: a VM não tem GPU acelerada (virtio-gpu sem venus);
# wlroots recusa rendering por software sem WLR_RENDERER_ALLOW_SOFTWARE=1.
# Em hardware real (Arc Meteor Lake) isso NÃO é necessário.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/vm-ssh.sh 'mkdir -p ~/.config/systemd/user/umbriel.service.d && cat > ~/.config/systemd/user/umbriel.service.d/software.conf <<EOF
[Service]
Environment=WLR_RENDERER_ALLOW_SOFTWARE=1
EOF
systemctl --user daemon-reload'
scripts/vm-ssh.sh 'echo bitcubo | sudo -S bash -c "mkdir -p /etc/systemd/system/greetd.service.d && cat > /etc/systemd/system/greetd.service.d/software.conf <<EOF
[Service]
Environment=WLR_RENDERER_ALLOW_SOFTWARE=1
EOF
systemctl daemon-reload && systemctl restart greetd"'
echo "override de software rendering aplicado (VM only); greeter reiniciado."