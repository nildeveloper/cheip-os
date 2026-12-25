#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Export the upstream release once. Apply only the fork's current source changes.
set -euo pipefail
[[ $# == 1 || $# == 2 ]] || { echo "Usage: $0 NEW_OUTPUT [NotoSansSC.ttf]" >&2; exit 2; }
device=$(realpath "$(dirname "$0")/..")
repo=$(git -C "$device" rev-parse --show-toplevel)
out=$(realpath -m "$1")
shift
pin=7dc9c942ef3161aa9e0b77b3aaf0bda952501049
# Compare the complete CI checkout with the exact upstream export.
if [[ ${GITHUB_ACTIONS:-} == true ]]; then
    git -C "$repo" diff --exit-code --name-only --no-renames "$pin" HEAD -- . \
        ':(exclude)devices/microsoft-makepeace/**' ':(exclude).github/workflows/makepeace.yml'
fi
mkdir -- "$out"
mkdir "$out/source"
git -C "$repo" archive "$pin" | tar -xf - -C "$out/source"
export GIT_CEILING_DIRECTORIES="$out"
git -C "$out/source" apply --whitespace=error "$device"/patches/{shell,services,browser}.patch
bash "$device/pkg/zh-CN/prepare.sh" "$out/source" "$out/rootfs" "$@"
