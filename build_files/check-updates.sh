#!/bin/bash
# Bit Cubo OS — preflight do build (roda DENTRO do container fedora-bootc:45).
# Compara o manifesto do último build (versões instaladas) com as versões
# disponíveis hoje nos mesmos repos que o build usa.
#
# Uso: check-updates.sh /manifest.json
# Saída: 0 = nada mudou (pular build); 10 = há atualização (buildar);
#        outro código = erro (o workflow trata como "buildar por segurança").
set -euo pipefail

MANIFEST="${1:?uso: check-updates.sh <manifest.json>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=packages.sh
source "${SCRIPT_DIR}/packages.sh"
# shellcheck source=repos.sh
source "${SCRIPT_DIR}/repos.sh"

setup_copr_repos
setup_vscodium_repo
setup_rpmfusion_repos
setup_uupd_repo

ALL_PKGS=(
  "${BITCUBO_PKGS_MAIN[@]}"
  "${BITCUBO_PKGS_CODIUM[@]}"
  "${BITCUBO_PKGS_CODECS[@]}"
  "${BITCUBO_PKGS_UPDATE[@]}"
)

AVAILABLE="$(mktemp)"
trap 'rm -f "${AVAILABLE}"' EXIT

# Consulta a versão mais nova de cada pacote gerenciado nos repos habilitados.
dnf5 -q repoquery --latest-limit 1 \
  --qf '%{name}\t%{evr}.%{arch}\n' \
  "${ALL_PKGS[@]}" | awk -F'\t' '$2 !~ /\.src$/' > "${AVAILABLE}"

changed=0
for pkg in "${ALL_PKGS[@]}"; do
  expected="$(jq -r --arg p "${pkg}" '.packages[$p] // empty' "${MANIFEST}")"
  if [ -z "${expected}" ]; then
    echo "AVISO: ${pkg} não está no manifesto do último build (buildar por segurança)."
    changed=1
    continue
  fi

  available="$(awk -F'\t' -v n="${pkg}" '$1 == n { print $2 }' "${AVAILABLE}" | sort -u | paste -sd, -)"
  if [ -z "${available}" ]; then
    echo "AVISO: ${pkg} não foi encontrado nos repositórios (buildar por segurança)."
    changed=1
    continue
  fi

  if ! printf '%s\n' "${available}" | tr ',' '\n' | grep -Fxq "${expected}"; then
    echo "UPDATE: ${pkg}: ${expected} -> ${available}"
    changed=1
  fi
done

if [ "${changed}" -eq 1 ]; then
  exit 10
fi
exit 0
