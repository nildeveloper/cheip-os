#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Fetch and verify the pinned ARMv7 inputs for the private libraries.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
cache=$(realpath "${1:?existing APK cache}")
while read -r digest repo name; do
    [[ "$name" =~ ^[a-z0-9.-]+\.apk$ && "$repo" =~ ^(main|community)$ ]]
    file="$cache/$name"
    if [[ ! -e $file && ! -L $file ]]; then
        tmp=$(mktemp "$cache/.download.XXXXXXXX")
        trap 'rm -f -- "$tmp"' EXIT
        curl --proto '=https' --proto-redir '=https' --max-time 90 --retry 2 -fsSL \
            "https://dl-cdn.alpinelinux.org/alpine/edge/$repo/armv7/$name" -o "$tmp"
        printf '%s  %s\n' "$digest" "$tmp" | sha256sum -c --quiet
        ln "$tmp" "$file"
        unlink "$tmp"
        trap - EXIT
    fi
    printf '%s  %s\n' "$digest" "$file" | sha256sum -c
done < "$here/armv7.lock"
