#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests on the host, no system fonts or installation required.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
src=$(realpath "${1:?path to a Cheip source tree}")
font=$(realpath "${2:?path to NotoSansSC.ttf}")
testdir=$(mktemp -d)
trap 'rm -rf -- "$testdir"' EXIT
cd "$testdir"
mkdir -p source/shell/{src,ui} source/translations
cp "$src/RELEASE" source/
cp "$src/translations/cheip-shell.pot" source/translations/
cp "$src/shell/build.rs" source/shell/
cp "$src"/shell/src/{lib,controller,ctl_clock,ctl_settings,calendar}.rs source/shell/src/
cp "$src"/shell/ui/{keyboard,setup,main,theme}.slint source/shell/ui/
bash "$here/prepare.sh" source overlay "$font"
if bash "$here/prepare.sh" source duplicate "$font"; then echo 'Second apply must fail' >&2; exit 1; fi
test ! -e duplicate
rustc --edition=2021 --test source/shell/src/pinyin.rs -o pinyin-tests
./pinyin-tests
cat > fonts.conf <<XML
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig><dir>$testdir/overlay/usr/share/fonts/cheip-zh</dir><cachedir>$testdir/cache</cachedir></fontconfig>
XML
FONTCONFIG_FILE="$testdir/fonts.conf" fc-match 'sans-serif:lang=zh-cn' --format '%{family}\n' |grep -F 'Noto Sans SC'
echo "PASS isolated overlay, repeated application blocked, Pinyin engine and font discovery"
