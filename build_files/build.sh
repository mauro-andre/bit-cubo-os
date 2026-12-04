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

### POLISH: Plymouth Bit Cubo (splash de boot)
cp -f /usr/share/pixmaps/bit-cubo-white.png /usr/share/plymouth/themes/bit-cubo/logo.png
mkdir -p /etc/plymouth
printf '[Daemon]\nTheme=bit-cubo\n' > /etc/plymouth/plymouthd.conf
plymouth-set-default-theme bit-cubo || true

### POLISH: GRUB Bit Cubo (tema + distributor)
cp -f /usr/share/backgrounds/bit-cubo/dark/bit-cubo-dark.png /usr/share/grub/themes/bit-cubo/background.png
mkdir -p /etc/default
cat > /etc/default/grub <<'EOF'
GRUB_DISTRIBUTOR="Bit Cubo OS"
GRUB_THEME=/usr/share/grub/themes/bit-cubo/theme.txt
GRUB_TIMEOUT=5
GRUB_TIMEOUT_STYLE=menu
GRUB_CMDLINE_LINUX="rhgb quiet"
EOF

### POLISH: release files com a marca
printf 'Bit Cubo OS release %s (Based on Fedora)\n' "$(. /etc/os-release; echo "$VERSION_ID")" > /etc/fedora-release
cp -f /etc/fedora-release /usr/lib/fedora-release 2>/dev/null || true

### initramfs com o tema Plymouth
KERNEL=$(ls /usr/lib/modules | head -1)
dracut --force --no-hostonly "/usr/lib/modules/${KERNEL}/initramfs.img" "${KERNEL}"