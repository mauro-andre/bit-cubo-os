# Bit Cubo OS — lista única de pacotes gerenciados pelo build.
# Usada pelo build.sh (instalação) e pelo preflight do workflow (check-updates.sh).
# Ao adicionar/remover pacote aqui, o build e a checagem diária andam juntos.

BITCUBO_PKGS_MAIN=(
  niri dms dux-greeter dux-search dux-calendar dux-files dux-edit dux-gop dux-icons
  matugen material-symbols-fonts qt6-qtmultimedia
  greetd chromium flatpak kitty jq acl wtype cava
  pipewire wireplumber pipewire-pulseaudio
  bluez upower power-profiles-daemon brightnessctl
  NetworkManager-wifi wpa_supplicant
  mesa-dri-drivers mesa-vulkan-drivers mesa-libEGL libglvnd-gles libglvnd-egl
  xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-gnome xdg-user-dirs
  google-noto-sans-fonts google-noto-emoji-fonts google-noto-sans-cjk-vf-fonts
  google-noto-sans-arabic-fonts google-noto-sans-hebrew-fonts google-noto-sans-devanagari-fonts
  google-noto-sans-bengali-fonts google-noto-sans-thai-fonts google-noto-sans-tamil-fonts
  google-noto-sans-telugu-fonts google-noto-sans-kannada-fonts google-noto-sans-malayalam-fonts
  google-noto-sans-gujarati-fonts google-noto-sans-gurmukhi-fonts google-noto-sans-oriya-fonts
  google-noto-sans-sinhala-fonts google-noto-sans-myanmar-fonts google-noto-sans-khmer-fonts
  google-noto-sans-lao-fonts google-noto-sans-georgian-fonts google-noto-sans-armenian-fonts
  google-noto-sans-ethiopic-fonts jetbrains-mono-fonts
  gnome-calculator fwupd glibc-langpack-en glibc-langpack-pt
  hunspell hunspell-en hunspell-pt-BR
  hicolor-icon-theme adwaita-icon-theme shared-mime-info desktop-file-utils
  gnome-keyring gnome-keyring-pam oo7-daemon oo7-portal pam_oo7 libnotify wl-clipboard cliphist grim slurp
  accountsservice git-core tmux
  bash-completion fzf zoxide eza bat ripgrep fd-find fastfetch btop just
  firewalld libva-intel-media-driver libva-utils
  papirus-icon-theme adw-gtk3-theme plymouth plymouth-scripts plymouth-plugin-two-step abattis-cantarell-fonts
  spice-vdagent qemu-guest-agent
  # Firmware/hardware do laptop (Intel AX211 Wi-Fi 6E, Bluetooth, áudio SOF Meteor Lake)
  iwlwifi-mvm-firmware iwlwifi-mld-firmware iwlwifi-dvm-firmware iwlegacy-firmware
  iwlbluetooth-firmware libertas-firmware intel-vsc-firmware
  alsa-sof-firmware alsa-ucm alsa-utils
)

BITCUBO_PKGS_CODIUM=(codium)

BITCUBO_PKGS_CODECS=(
  ffmpeg ffmpeg-libs
  gstreamer1-plugins-good gstreamer1-plugins-bad-free
  gstreamer1-plugins-ugly gstreamer1-plugins-bad-freeworld
  gstreamer1-plugin-openh264
)

BITCUBO_PKGS_UPDATE=(uupd)
