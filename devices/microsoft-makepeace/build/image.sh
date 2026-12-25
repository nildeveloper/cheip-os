#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
umask 022
d=$(realpath "$(dirname "$0")")
[[ $# == 5 ]] || { echo "Usage: image.sh BASE.img.xz PREPARED SHELL KERNEL_PAYLOAD NEW_OUTPUT" >&2; exit 2; }
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
[[ "$(cat "$4/kernelrelease.txt")" == 6.16.12-makepeace ]]
bash "$d/check.sh" "$2/source"
cache=${APK_CACHE:-$work/apks}
mkdir -p "$cache"
bash "$d/../pkg/runtime/fetch.sh" "$cache"
bash "$d/stage.sh" "$2" "$3" "$4" "$cache" "$work/root"
python3 -B "$d/assemble.py" "$1" "$4" "$work/root" "$5"
(cd "$5"; sha256sum -c SHA256SUMS)
