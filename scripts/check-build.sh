#!/usr/bin/env bash
# Bit Cubo OS — checagem de atualizações antes do build (chamada pelo workflow).
# Uso: scripts/check-build.sh <manifest.json> [digest_da_base_atual]
# Exit: 0 = nada mudou (pular build); 10 = há atualização (buildar);
#       outro código = erro (workflow deve buildar por segurança).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MANIFEST="${1:?uso: check-build.sh <manifest.json> [base_digest_atual]}"
MANIFEST="$(readlink -f "${MANIFEST}")"
BASE_IMAGE="quay.io/fedora/fedora-bootc:45"
BASE_DIGEST="${2:-}"

if [ -z "${BASE_DIGEST}" ]; then
  podman pull -q "${BASE_IMAGE}" >/dev/null
  BASE_DIGEST="$(podman image inspect --format '{{.Digest}}' "${BASE_IMAGE}")"
fi

MANIFEST_BASE="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("base_digest", ""))' "${MANIFEST}")"
if [ "${MANIFEST_BASE}" != "${BASE_DIGEST}" ]; then
  echo "BASE: ${MANIFEST_BASE:-?} -> ${BASE_DIGEST}"
  exit 10
fi

podman run --rm --security-opt label=disable \
  -v "${ROOT}/build_files:/ctx:ro" \
  -v "${MANIFEST}:/manifest.json:ro" \
  "${BASE_IMAGE}" \
  bash /ctx/check-updates.sh /manifest.json
