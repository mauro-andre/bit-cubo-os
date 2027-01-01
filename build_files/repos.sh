# Bit Cubo OS — setup dos repositórios externos usados no build.
# Usado pelo build.sh e pelo preflight do workflow (check-updates.sh),
# para que a checagem enxergue exatamente os mesmos repos/versões do build.
# Os repos ficam habilitados só durante o build/checagem; a imagem final
# desliga todos (updates vêm via bootc/uupd).

setup_copr_repos() {
  local fedora_ver
  fedora_ver="$(rpm -E %fedora)"
  # duxlabs/dux-repo: dux-qt-runtime, suíte Dux, matugen, material-symbols-fonts
  # duxlabs/dms: dms + dms-cli
  # yalter/niri: niri + xwayland-satellite
  for repo in "duxlabs/dux-repo" "duxlabs/dms" "yalter/niri"; do
    local owner="${repo%/*}"
    local name="${repo#*/}"
    curl -4 -fsSL --connect-timeout 15 --max-time 180 --retry 5 --retry-all-errors --retry-delay 2 \
      "https://copr.fedorainfracloud.org/coprs/${owner}/${name}/repo/fedora-${fedora_ver}/${owner}-${name}-fedora-${fedora_ver}.repo" \
      -o "/etc/yum.repos.d/copr-${owner}-${name}.repo"
  done
}

setup_vscodium_repo() {
  curl -4 -fsSL --connect-timeout 15 --max-time 180 --retry 5 --retry-all-errors --retry-delay 2 \
    https://repo.vscodium.dev/vscodium.gpg -o /etc/pki/rpm-gpg/RPM-GPG-KEY-vscodium
  rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-vscodium
  cat > /etc/yum.repos.d/vscodium.repo <<'EOF'
[vscodium]
name=VSCodium Repo
baseurl=https://repo.vscodium.dev/rpm
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-vscodium
metadata_expire=1h
EOF
}

setup_rpmfusion_repos() {
  local fedora_ver
  fedora_ver="$(rpm -E %fedora)"
  # download1 direto (metalink/mirrors dão DNS instável em container)
  curl -4 -fsSL --connect-timeout 15 --max-time 180 --retry 5 --retry-all-errors --retry-delay 2 \
    "https://download1.rpmfusion.org/free/fedora/rpmfusion-free-release-${fedora_ver}.noarch.rpm" \
    -o /tmp/rpmfusion-free-release.rpm
  curl -4 -fsSL --connect-timeout 15 --max-time 180 --retry 5 --retry-all-errors --retry-delay 2 \
    "https://download1.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${fedora_ver}.noarch.rpm" \
    -o /tmp/rpmfusion-nonfree-release.rpm
  dnf5 install -y /tmp/rpmfusion-free-release.rpm /tmp/rpmfusion-nonfree-release.rpm
  rm -f /tmp/rpmfusion-free-release.rpm /tmp/rpmfusion-nonfree-release.rpm
  local repo_file
  for repo_file in /usr/share/dnf5/repos.d/rpmfusion-*.repo /etc/yum.repos.d/rpmfusion-*.repo; do
    [ -e "$repo_file" ] || continue
    sed -i -E \
      -e 's|^#?baseurl=http://download1.rpmfusion.org|baseurl=https://download1.rpmfusion.org|' \
      -e 's|^metalink=.*|#metalink=|' \
      "$repo_file"
  done
}

setup_uupd_repo() {
  # uupd (ublue-os): motor de update bootc+flatpak+fwupd(notify)
  local fedora_ver
  fedora_ver="$(rpm -E %fedora)"
  curl -4 -fsSL --connect-timeout 15 --max-time 180 --retry 5 --retry-all-errors --retry-delay 2 \
    "https://copr.fedorainfracloud.org/coprs/ublue-os/packages/repo/fedora-${fedora_ver}/ublue-os-packages-fedora-${fedora_ver}.repo" \
    -o /etc/yum.repos.d/ublue-os-packages.repo
}

disable_external_repos() {
  local repo_file
  for repo_file in /etc/yum.repos.d/copr-*.repo; do
    [ -e "$repo_file" ] || continue
    sed -i 's/^enabled=1/enabled=0/' "$repo_file"
  done
  if [ -e /etc/yum.repos.d/vscodium.repo ]; then
    sed -i 's/^enabled=1/enabled=0/' /etc/yum.repos.d/vscodium.repo
  fi
  for repo_file in /usr/share/dnf5/repos.d/rpmfusion-*.repo /etc/yum.repos.d/rpmfusion-*.repo; do
    [ -e "$repo_file" ] || continue
    sed -i 's/^enabled=1/enabled=0/' "$repo_file"
  done
  if [ -e /etc/yum.repos.d/ublue-os-packages.repo ]; then
    sed -i 's/^enabled=1/enabled=0/' /etc/yum.repos.d/ublue-os-packages.repo
  fi
}
