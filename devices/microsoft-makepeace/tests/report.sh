#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Run on the phone. No device writes, scans, address lists or raw logs.
set -u
root=${SYSROOT:-/sys}
tree=$root/firmware/devicetree/base/soc
mss=$tree/remoteproc@fc880000
wifi=$tree/remoteproc@fb204000/smd-edge/wcnss/wifi
read_first() { if [ -r "$1" ]; then head -n 1 "$1"; else echo unknown; fi; }
echo "kernel=$(uname -r)"
echo "uptime=$(cut -d' ' -f1 /proc/uptime)"
if [ -r "$mss/compatible" ]; then
    echo "mss=$(tr -d '\000' < "$mss/compatible")"
    if [ -e "$mss/qcom,ext-bhs-reg" ]; then echo ext-bhs=present; else echo ext-bhs=absent; fi
else echo mss=unknown; fi
if [ -r "$wifi/interrupts" ]; then
    echo "wlan-irqs=$(od -An -tx1 "$wifi/interrupts" | tr -d ' \n')"
fi
for p in "$root"/class/remoteproc/remoteproc*; do
    [ -r "$p/name" ] || continue
    case "$(read_first "$p/name")" in
        fc880000.remoteproc) name=mss ;;
        fb204000.remoteproc) name=wcnss ;;
        adsp|fe200000.remoteproc) name=adsp ;;
        *) continue ;;
    esac
    echo "$name-state=$(read_first "$p/state")"
done
echo "wifi-carrier=$(read_first "$root/class/net/wlan0/carrier" 2>/dev/null || echo unknown)"
if [ -d "$root/class/nfc/nfc0" ]; then echo nfc=registered; else echo nfc=unobserved; fi
for p in "$root"/bus/iio/devices/iio:device*/name; do
    if [ -f "$p" ] && grep -qi bma "$p"; then echo bma=registered; break; fi
done
if [ -r /var/log/cheip-firmware.txt ]; then
    grep -E '^rm1096-boot=[a-z-]+ at=[0-9.]+$' /var/log/cheip-firmware.txt || :
fi
if log=$(dmesg 2>/dev/null); then
    printf '%s\n' "$log" | awk '
        /start rsp: len 144 status 38,/ { bad++ }
        /wcn36xx: firmware WLAN version/ { ready++ }
        /wlan0: associated/ { assoc++ }
        END { print "hal38=" bad+0, "wlan-success=" ready+0, "associations=" assoc+0 }
    '
else echo kernel-log=unavailable; fi
