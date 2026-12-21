#!/usr/bin/env bash
# Gera output/qcow2/disk.qcow2 LOCALMENTE sem sudo:
#   image-builder-cli (rootless, pipeline osbuild em VM via --in-vm/KVM)
#   a partir da imagem OCI local no storage rootless do podman.
# Uso: scripts/build-vm-image.sh [imagem:tag]
#   imagem padrão: localhost/bit-cubo-os:dux (ou IMAGE=...)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
IMAGE="${1:-${IMAGE:-localhost/bit-cubo-os:dux}}"
IB="${IMAGE_BUILDER_IMAGE:-ghcr.io/osbuild/image-builder-cli:latest}"
OUT="$ROOT/output"
mkdir -p "$OUT/qcow2" output/vm
rm -f "$OUT/qcow2/disk.qcow2"

if ! podman image exists "$IMAGE"; then
  echo "erro: imagem local '$IMAGE' não existe (podman build -t $IMAGE .)." >&2
  exit 1
fi

GRAPHROOT="$(readlink -f "$(podman info --format '{{.Store.GraphRoot}}')")"
echo "→ image-builder-cli rootless (--in-vm) de $IMAGE (storage: $GRAPHROOT)"
podman run --rm \
  --privileged \
  --device /dev/kvm \
  --security-opt label=disable \
  -v "$ROOT/disk_config/disk.toml:/blueprint.toml:ro" \
  -v "$OUT:/output" \
  -v "$GRAPHROOT:/var/lib/containers/storage" \
  "$IB" \
  build \
  --in-vm \
  --bootc-ref "$IMAGE" \
  --bootc-default-fs btrfs \
  --blueprint /blueprint.toml \
  --image-size "20 GiB" \
  --output-dir /output/qcow2 \
  --output-name disk \
  qcow2

ls -lh "$OUT/qcow2/disk.qcow2"
echo "✓ $OUT/qcow2/disk.qcow2"
