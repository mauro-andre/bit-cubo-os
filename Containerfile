# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

# Bit Cubo Web: builder do host CEF + daemon/CLI Rust (artefatos vão para a imagem final)
FROM registry.fedoraproject.org/fedora:45 AS bitcubo-web-builder
ARG CEF_URL=https://github.com/mauro-andre/bit-cubo-os/releases/download/cef-150.0.26-custom.3/cef_150_custom_linux64.tar.xz
ARG CEF_SHA256=c962fb510dd6dd049595171eee57e313a8781443cae15144d16b31d40bcae5b6
RUN dnf -q install -y --setopt=install_weak_deps=False \
      gcc-c++ cmake ninja-build pkgconf-pkg-config \
      gtk3-devel nss-devel libXScrnSaver-devel alsa-lib-devel at-spi2-core-devel \
      cups-devel libdrm-devel mesa-libgbm-devel libxkbcommon-devel pango-devel \
      cairo-devel libX11-devel libXcomposite-devel libXdamage-devel \
      libXrandr-devel libXext-devel expat-devel \
      rust cargo curl xz tar ca-certificates findutils python3 \
  && dnf clean all
COPY bitcubo-web /src/bitcubo-web
RUN CEF_URL="${CEF_URL}" CEF_SHA256="${CEF_SHA256}" \
    bash /src/bitcubo-web/scripts/build-artifacts.sh

# Base Image
# Fedora atomic limpo, versão pinada (reprodutível). O desktop (niri/Dux)
# é 100% customização nossa — sem bagagem de outro desktop.
# Alvo: laptop Intel Core Ultra 9 185H + Arc (Meteor Lake) — kernel/Mesa do Fedora 45 suportam.
FROM quay.io/fedora/fedora-bootc:45

# Digest da imagem base (injetado pelo Justfile) — vai para o build-manifest.json
# usado pelo preflight do workflow para decidir se rebuilda.
ARG BASE_IMAGE_DIGEST=unknown

# Liga o pacote GHCR a este repo (write do GITHUB_TOKEN em workflows depende disso).
# https://docs.github.com/en/packages/learn-github-packages/connecting-a-repository-to-a-package
LABEL org.opencontainers.image.source=https://github.com/mauro-andre/bit-cubo-os

# Bit Cubo Web: host CEF + runtime + daemon/CLI
COPY --from=bitcubo-web-builder /out/bin/bitcubo-web /usr/bin/bitcubo-web
COPY --from=bitcubo-web-builder /out/bin/bitcubo-webd /usr/bin/bitcubo-webd
COPY --from=bitcubo-web-builder /out/host /usr/libexec/bitcubo-web

# Bit Cubo Shell + bitcubo-ui (shell padrão da imagem; DMS fica como rollback)
# Os defaults do sistema ficam em /usr/share/bit-cubo/shell/defaults.json (system_files).
COPY bitcubo-desktop/ /usr/share/bit-cubo/shell/

### [IM]MUTABLE /opt
## Some bootable images, like Fedora, have /opt symlinked to /var/opt, in order to
## make it mutable/writable for users. However, some packages write files to this directory,
## thus its contents might be wiped out when bootc deploys an image, making it troublesome for
## some packages. Eg, google-chrome, docker-desktop.
##
## Uncomment the following line if one desires to make /opt immutable and be able to be used
## by the package manager.

# RUN rm /opt && mkdir /opt

### MODIFICATIONS
## make modifications desired in your image and install packages by modifying the build.sh script
## the following RUN directive does all the things required to run "build.sh" as recommended.

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build.sh

### LINTING
## Verify final image and contents are correct.
RUN bootc container lint
