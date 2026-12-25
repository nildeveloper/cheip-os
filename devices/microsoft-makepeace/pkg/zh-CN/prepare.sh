#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Operate on a disposable source export and a new staging directory only.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
if [[ $# -lt 2 || $# -gt 3 ]]; then
    echo "Usage: bash prepare.sh exported-source new-root-overlay [NotoSansSC.ttf]" >&2
    exit 2
fi
tree=$(realpath "$1")
stage=$(realpath -m "$2")
[[ "$tree" != / && "$stage" != / && ! -e "$stage" && ! -L "$stage" ]]
[[ "$(cat "$tree/RELEASE")" = 0.6.46 && ! -e "$tree/.git" ]]
for f in translations/zh shell/src/pinyin.txt shell/src/pinyin.rs; do
    [[ ! -e "$tree/$f" && ! -L "$tree/$f" ]]
done
export GIT_CEILING_DIRECTORIES="$(dirname "$tree")"
git -C "$tree" apply --whitespace=error --check "$here/../../patches/zh.patch"
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
if [[ $# == 3 ]]; then
    cp -- "$3" "$temp/font.ttf"
else
    curl -fsSL --retry 2 --max-time 120 \
        'https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf' -o "$temp/font.ttf"
fi
echo "a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da  $temp/font.ttf" | sha256sum -c -
python3 -B "$here/dictionary.py" "$temp/font.ttf" "$temp/pinyin.txt"
echo "1445cda15f7fcdcfdc18e17a8b8083b26618f5b94b720bbaac9612e615fb1c23  $temp/pinyin.txt" | sha256sum -c -
python3 -B "$here/check.py" "$tree/translations/cheip-shell.pot" "$temp/font.ttf" "$temp/pinyin.txt"
mkdir -- "$stage"
install -Dm644 "$temp/font.ttf" "$stage/usr/share/fonts/cheip-zh/NotoSansSC.ttf"
install -d "$stage/usr/share/licenses/cheip-zh"
install -m644 "$here"/licenses/* "$stage/usr/share/licenses/cheip-zh/"
git -C "$tree" apply --whitespace=error "$here/../../patches/zh.patch"
install -m644 "$here/pinyin.rs" "$temp/pinyin.txt" "$tree/shell/src/"
po=translations/zh/LC_MESSAGES/cheip-shell.po
install -Dm644 "$here/cheip-shell.po" "$tree/$po"
echo 'Chinese source and rootfs overlay staged in separate directories.'
