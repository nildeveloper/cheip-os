#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Requires only the checked-out sources and a prepared export.
set -euo pipefail
d=$(realpath "$(dirname "$0")")
src=$(realpath "${1:?prepared source}")
device=$(dirname "$d")
x=$device/tests
python3 "$device/../../tools/device_check.py" "$device"
sh -n "$device/build.sh"
for f in "$d"/*.sh "$x"/*.sh "$device"/kernel/*.sh "$device"/pkg/{zh-CN,runtime}/*.sh; do bash -n "$f"; done
for f in cheip-helper cheip-session cheip-firmware; do sh -n "$src/system/$f"; done
for f in "$device"/pkg/runtime/{protect-services,makepeace-memory}; do sh -n "$f"; done
sh "$x/boot-test.sh" "$src/system/cheip-firmware"
sh "$x/nv-test.sh" "$src/system/cheip-firmware" "$src/firmware/WCNSS_qcom_wlan_nv_wcn3620.bin"
sh "$x/backup-test.sh" "$src/system/cheip-firmware"
python3 -B "$d/checks.py" "$src"
