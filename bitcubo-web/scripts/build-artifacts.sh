#!/bin/bash
# Bit Cubo OS — build do host CEF e do bitcubo-webd para a imagem.
# Roda no estágio builder do Containerfile (Fedora), com o repo em /src/bitcubo-web.
set -euo pipefail

WORK="${WORK_DIR:-/tmp/bitcubo-web-build}"
OUT="${OUT_DIR:-/out}"
CEF_URL="${CEF_URL:-https://github.com/mauro-andre/bit-cubo-os/releases/download/cef-150.0.26-custom.2/cef_150_custom_linux64.tar.xz}"
CEF_SHA256="${CEF_SHA256:-e0613b6b87fac98f93392c0c73b69809884a52bd8c556f611daa4ba9d99f9dc5}"
JOBS="${JOBS:-$(nproc)}"
SRC="${SRC_DIR:-/src/bitcubo-web}"

mkdir -p "$OUT/bin" "$OUT/host"
rm -rf "$WORK"
mkdir -p "$WORK"

echo "[bitcubo-web] baixando CEF: $CEF_URL"
curl -fsSL --retry 5 --retry-connrefused --retry-delay 2 \
  -o "$WORK/cef.tar.xz" "$CEF_URL"
echo "${CEF_SHA256}  $WORK/cef.tar.xz" | sha256sum -c -

echo "[bitcubo-web] extraindo CEF"
tar -xJf "$WORK/cef.tar.xz" -C "$WORK"
CEF_ROOT="$(find "$WORK" -mindepth 1 -maxdepth 1 -type d -name 'cef_binary_*' | head -n1)"
if [ -z "$CEF_ROOT" ]; then
  echo "[bitcubo-web] diretório cef_binary_* não encontrado" >&2
  exit 1
fi

rm -rf "$CEF_ROOT/tests/bitcubo-web-host"
cp -a "$SRC/host" "$CEF_ROOT/tests/bitcubo-web-host"
printf '\nadd_subdirectory(tests/bitcubo-web-host)\n' >> "$CEF_ROOT/CMakeLists.txt"

echo "[bitcubo-web] compilando host CEF"
cmake -S "$CEF_ROOT" -B "$CEF_ROOT/build" -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build "$CEF_ROOT/build" --target bitcubo-web-host -j"$JOBS"

echo "[bitcubo-web] compilando daemon/CLI Rust"
cargo build --release --manifest-path "$SRC/daemon/Cargo.toml"

RELEASE_DIR="$CEF_ROOT/build/tests/bitcubo-web-host/Release"
cp -a "$RELEASE_DIR/." "$OUT/host/"
install -Dm0755 "$RELEASE_DIR/bitcubo-web-host" "$OUT/host/bitcubo-web-host"
install -Dm0755 "$SRC/daemon/target/release/bitcubo-web" "$OUT/bin/bitcubo-web"
install -Dm0755 "$SRC/daemon/target/release/bitcubo-webd" "$OUT/bin/bitcubo-webd"
chmod 4755 "$OUT/host/chrome-sandbox" || true
echo "[bitcubo-web] artefatos prontos em $OUT"
