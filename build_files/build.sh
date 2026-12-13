#!/bin/bash

set -ouex pipefail

# Copy the contents of system_files/ of the git repo to /
cp -avf "/ctx/system_files"/. /

### Install packages
# Desktop Bit Cubo (Umbriel + Noctalia + Luciole + Greeter), motor PWA (Chromium)
# e o plugin bitcubo/pwa entram aqui nas próximas iterações.
# COPRs são habilitados durante o build e DESABILITADOS no final pra não
# vazarem pra imagem final (padrão do template).

### Services
# (systemd user services do Noctalia/sessão entram com o desktop)