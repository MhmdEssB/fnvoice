#!/bin/bash
# Fetches TinyASR (https://github.com/dkaraush/tinyasr, Apache 2.0) at a fixed commit,
# builds its library and unpacks the models FnVoice ships. Run once, by build.sh.
set -euo pipefail

COMMIT="c2e03f26442ab2e4b9e14c3919a85eede2f86d84"
PACKS=(fr-de.tzf en-es-it-pt.tzf ar.tzf tr-az.tzf zh.tzf silero_vad.onnx tinypar.tpar)

cd "$(dirname "$0")"
command -v cargo >/dev/null || { echo "Rust is needed to build TinyASR: install it from https://rustup.rs, then try again." >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
git -C "$WORK" init -q
git -C "$WORK" remote add origin https://github.com/dkaraush/tinyasr.git
git -C "$WORK" sparse-checkout set --no-cone '/*' '!/web/' '!/models/*' "${PACKS[@]/%/.gz}"
git -C "$WORK" fetch -q --depth 1 --filter=blob:none origin "$COMMIT"
git -C "$WORK" checkout -q FETCH_HEAD

(cd "$WORK" && MACOSX_DEPLOYMENT_TARGET=14.0 RUSTFLAGS="--remap-path-prefix=$WORK=tinyasr" cargo build --release --features c-api)
mkdir -p lib models
cp "$WORK/target/release/libtinyasr.a" lib/
for pack in "${PACKS[@]}"; do gunzip -c "$WORK/models/$pack.gz" > "models/$pack"; done
echo "TinyASR ready."
