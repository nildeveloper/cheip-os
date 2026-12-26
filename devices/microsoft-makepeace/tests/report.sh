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
# Only count registered CCI clients. Never open an adapter or wake a sensor.
camss=$tree/camss@fda0ac00
if [ -r "$camss/status" ]; then
    echo "camss=$(tr -d '\000' < "$camss/status")"
else echo camss=unknown; fi
adapters=0 clients=0 bound=0
for bus in "$root"/bus/i2c/devices/i2c-*; do
    [ "$(read_first "$bus/name")" = Qualcomm-CCI ] || continue
    adapters=$((adapters + 1))
    for client in "$root"/bus/i2c/devices/"${bus##*-}"-????; do
        [ -d "$client" ] || continue
        clients=$((clients + 1))
        if [ -L "$client/driver" ]; then bound=$((bound + 1)); fi
    done
done
echo "cci-adapters=$adapters clients=$clients bound=$bound"
# Mux adapter numbers can vary at boot. Match the firmware node instead.
for client in "$root"/bus/i2c/devices/*-0010; do
    [ -L "$client/of_node" ] || continue
    case "$(readlink -f "$client/of_node")" in
        */camera-mux/i2c-mux/i2c@0/camera@10) side=rear ;;
        */camera-mux/i2c-mux/i2c@1/camera@10) side=front ;;
        *) continue ;;
    esac
    driver=unbound
    if [ -L "$client/driver" ]; then driver=$(basename "$(readlink "$client/driver")"); fi
    echo "camera=$side driver=$driver runtime=$(read_first "$client/power/runtime_status")"
done
# A registered capture path can serve a test pattern without any sensor.
csids=0 captures=0
for name in "$root"/class/video4linux/*/name; do
    [ -r "$name" ] || continue
    case "$(read_first "$name")" in
        msm_csid[01]) csids=$((csids + 1)) ;;
        msm_vfe0_video[0-2]) captures=$((captures + 1)) ;;
    esac
done
echo "camss-csid=$csids capture-nodes=$captures"
# RPM and SPMI can expose separate views of the same physical rail.
for reg in "$root"/class/regulator/regulator.*; do
    [ -r "$reg/name" ] || continue
    rail=$(read_first "$reg/name")
    case "$rail" in l19|lvs1|cam-rear|cam-front) ;; *) continue ;; esac
    case "$(readlink -f "$reg/device" 2>/dev/null)" in
        */rpm-requests:*|*:rpm-requests:*) provider=rpm ;;
        */spmi-*) provider=spmi ;;
        *) provider=unknown ;;
    esac
    echo "camera-rail=$rail provider=$provider state=$(read_first "$reg/state") configured-uV=$(read_first "$reg/microvolts") users=$(read_first "$reg/num_users")"
done
if [ -r /var/log/cheip-firmware.txt ]; then
    grep -E '^rm1096-boot=[a-z-]+ at=[0-9.]+$' /var/log/cheip-firmware.txt || :
fi
# Only report phase names and monotonic seconds for the running shell.
if [ -r /var/log/cheip-shell.log ]; then
    awk -v pid="$(pidof cheip-shell 2>/dev/null)" '
        $1=="cheip-shell:" && $2=="startup" && $4=="pid=" pid &&
        $3 ~ /^phase=(entry|window-start|window-ready|event-loop)$/ &&
        $5 ~ /^boot_s=[0-9]+[.][0-9]+$/ {print $3, $5}
        $1=="cheip-frames:" && $2=="pid=" pid && $4=="first=true" &&
        $3 ~ /^boot_s=[0-9]+[.][0-9]+$/ {print "phase=first-frame", $3}
    ' /var/log/cheip-shell.log
fi
if log=$(dmesg 2>/dev/null); then
    printf '%s\n' "$log" | awk '
        function stamp(name, line) {
            if (match(line, /^\[ *[0-9]+\.[0-9]+\]/))
                print name "=" (substr(line, 2, RLENGTH-2) + 0)
        }
        /start rsp: len 144 status 38,/ { if (!bad++) stamp("first-hal38-s", $0) }
        /wcn36xx: firmware WLAN version/ { if (!ready++) stamp("first-wlan-ready-s", $0) }
        /wlan0: associated/ { if (!assoc++) stamp("first-association-s", $0) }
        END { print "hal38=" bad+0, "wlan-success=" ready+0, "associations=" assoc+0 }
    '
else echo kernel-log=unavailable; fi
