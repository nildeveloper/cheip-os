#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build in an exported tree with the same device renderer as the tested port.
set -euo pipefail
device=$(realpath "$(dirname "$0")/..")
src=$(realpath "${1:?prepared source}")
SYSROOT=$(realpath "${2:?armv7 sysroot}")
out=$(realpath -m "${3:?output binary}")
export CHEIP_ARCH=armv7
cd "$src/shell"
[[ $(cat ../RELEASE) == 0.6.46 && -f src/pinyin.rs && ! -e ../.git ]]
python3 "$device/build/prepare-femtovg.py"
. ../scripts/cross-env.sh
python3 - <<'PY'
from pathlib import Path
for filename, marker in [('Cargo.toml', '[package]'), ('Cargo.lock', 'name = "cheip-shell"')]:
    path = Path(filename)
    start, delim, rest = path.read_text().partition(marker)
    if not delim or not rest.partition("version = ")[2].startswith('"0.0.0"'):
        raise ValueError("expected a fresh 0.6.46 export")
    path.write_text(start + delim + rest.replace('version = "0.0.0"', 'version = "0.6.46"', 1))
PY
cargo --config profile.release.lto=false --config profile.release.opt-level=1 \
    --config profile.release.codegen-units=16 --config profile.release.package.cheip-shell.codegen-units=16 \
    --config profile.release.package.cheip-shell.opt-level=1 build --locked --release \
    --target "$RTARGET" --no-default-features --features device --bin cheip-shell
llvm-strip --strip-all -o "$out" "${CARGO_TARGET_DIR:-target}/$RTARGET/release/cheip-shell"
file "$out" | grep 'ARM'
