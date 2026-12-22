# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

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
