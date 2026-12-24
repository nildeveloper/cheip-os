#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
TMPD=$(mktemp -d)
trap 'rm -rf "$TMPD"' EXIT
sed -n '/^wifi_nv_install() (/,/^# End RM-1096 NV helper/p' "$1" > "$TMPD/helper"
. "$TMPD/helper"
NV=$TMPD/radio/nv.bin
SHIPPED_NV=$TMPD/shipped
cp "$2" "$SHIPPED_NV"
wifi_nv_install
cmp "$2" "$NV"
test -e "$TMPD/cheip-nv-new"
rm "$TMPD/cheip-nv-new"
wifi_nv_install
test ! -e "$TMPD/cheip-nv-new"
printf 'local' > "$NV"
if wifi_nv_install; then exit 1; fi
test "$(cat "$NV")" = local
rm "$NV"
ln -s "$SHIPPED_NV" "$NV"
if wifi_nv_install; then exit 1; fi
test -L "$NV"
rm "$NV"
if [ -n "${3:-}" ]; then
    cp "$3" "$NV"
    wifi_nv_install
    cmp "$2" "$NV"
    rm "$TMPD/cheip-nv-new"
    cp "$3" "$NV"
fi
echo broken > "$SHIPPED_NV"
if wifi_nv_install; then exit 1; fi
if [ -n "${3:-}" ]; then cmp "$3" "$NV"; else test ! -e "$NV"; fi
test ! -e "$TMPD/cheip-nv-new"
test -z "$(find "$TMPD/radio" -name 'nv.bin.*')"
if grep -q 'cp .*"\$nv" "\$NV"\|cp .*PROVISION.*"\$NV"' "$1"; then exit 1; fi
echo 'PASS: pinned WCN3620 NV, atomic update, no DPP fallback or local overwrite'
