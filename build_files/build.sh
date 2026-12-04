#!/bin/bash

set -ouex pipefail

# Copy the contents of system_files/ of the git repo to /
cp -avf "/ctx/system_files"/. /

### Install packages (GNOME polish + browser; gaming/containers ja vem no Bazzite)
dnf5 install -y \
    gnome-shell-extension-dash-to-panel \
    gnome-shell-extension-appindicator \
    gnome-shell-extension-blur-my-shell \
    gnome-shell-extension-just-perfection \
    gnome-shell-extension-gamemode \
    gnome-tweaks \
    distrobox \
    chromium

dnf5 remove -y firefox firefox-langpacks

### GNOME system-wide config (tema/wallpaper/extensoes/atalho Gaming Mode)
dconf update

### Branding Bit Cubo (ID=fedora p/ bootc-image-builder reconhecer a distro)
sed -i \
    -e 's/^NAME=.*/NAME="Bit Cubo OS"/' \
    -e 's/^PRETTY_NAME=.*/PRETTY_NAME="Bit Cubo OS"/' \
    -e 's/^ID=.*/ID=fedora/' \
    /usr/lib/os-release
printf 'VARIANT_ID=bit-cubo\nDEFAULT_HOSTNAME=bit-cubo\nLOGO=bit-cubo\nHOME_URL=https://github.com/mauro-andre/bit-cubo-os\n' >> /usr/lib/os-release

### Cleanup /var para o bootc container lint (var-tmpfiles)
dnf5 clean all
rm -rf /var/lib/dnf/repos /var/cache/dnf /var/log/dnf5.log*
### bootc lint: /usr/etc e /run nao devem ir na imagem
rm -rf /usr/etc /run/dnf