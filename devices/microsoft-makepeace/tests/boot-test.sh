#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Source only the extracted helpers. Never access an actual radio or call nmcli.
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sed -n '/^boot_stamp() {/,/^# End RM-1096 Wi-Fi helpers/p' "$1" |
    sed 's|/sys/class/|$tmp/|g' > "$tmp/boot"
test -s "$tmp/boot"
. "$tmp/boot"
LOG=$tmp/log
mkdir -p "$tmp/net/wlan0"
wifi_dev=$tmp/remoteproc/remoteproc0
mss=$tmp/remoteproc/remoteproc2
mkdir -p "$wifi_dev" "$mss"
echo fb204000.remoteproc > "$wifi_dev/name"
echo qcom/msm8926/microsoft/superman/wcnss.mbn > "$wifi_dev/firmware"
echo fc880000.remoteproc > "$mss/name"
echo offline > "$mss/state"
echo modem.mbn > "$mss/firmware"
reset_case() {
    : > "$LOG"
    : > "$tmp/waits"
    : > "$tmp/requests"
    echo 0 > "$tmp/net/wlan0/carrier"
    echo running > "$wifi_dev/state"
    echo 0 > "$tmp/count"
    outcome=ok
    rm -rf "$tmp/bluetooth"
}
ip() { return 0; }
sleep() {
    echo "$1" >> "$tmp/waits"
    if [ "$1" = 3 ] && [ "$(cat "$wifi_dev/state")" = stop ]; then
        if [ "$outcome" = held ]; then
            echo running > "$wifi_dev/state"
        else
            echo offline > "$wifi_dev/state"
        fi
    fi
    if [ "$1" = 1 ] && [ "$outcome" = auto ]; then
        echo running > "$wifi_dev/state"
    fi
    if [ "$1" = 4 ]; then
        test "$(cat "$wifi_dev/state")" = start
        echo running > "$wifi_dev/state"
        if [ "$outcome" = fail ]; then
            echo "$(($(cat "$tmp/count")+1))" > "$tmp/count"
        elif [ "$outcome" != stale ]; then
            echo 1 > "$tmp/net/wlan0/carrier"
        fi
    fi
}
part() { echo "$*" >> "$LOG"; }
timeout() {
    case "$*" in
        '2 nmcli -t -f DEVICE,STATE device') [ "$outcome" != nonm ] || return 1; echo wlan0:connected ;;
        '3 nmcli device set wlan0 autoconnect yes') : ;;
        '4 nmcli --wait 0 device connect wlan0') echo connect >> "$tmp/requests"; return 124 ;;
        *) exit 77 ;;
    esac
}
dmesg() {
    [ "$outcome" != unavailable ] || return 1
    i=$(cat "$tmp/count")
    while [ "$i" -gt 0 ]; do
        echo "[$(( $(cat "$tmp/count")-i )).1] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1.5 1.2"
        if [ "$outcome" != generic ]; then
            status=38
            [ "$outcome" != other ] || status=380
            echo "wcn36xx: ERROR start rsp: len 144 status $status, raw 01"
            echo "wcn36xx: ERROR start rsp: stations 0 bssids 0 api 0.0.0.0"
        fi
        echo 'wcn36xx: ERROR Failed to start chip'
        i=$((i-1))
    done
    case "$outcome" in
        healthy) echo 'wcn36xx: firmware WLAN version ok' ;;
        reboot) echo '[77.3] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1.5 1.2' ;;
    esac
    echo 'irrelevant failed to start'
}
reset_case
echo 5 > "$tmp/count"
wifi_retry
wifi_associate
test "$(grep -c '^rm1096-boot=wifi-restart ' "$LOG")" = 1
test "$(paste -sd, "$tmp/waits")" = 6,3,4
test ! -s "$tmp/requests"
reset_case
echo 1 > "$tmp/net/wlan0/carrier"
echo 5 > "$tmp/count"
wifi_retry
wifi_associate
test "$(cat "$tmp/waits")" = 6
reset_case
wifi_retry
wifi_associate
test "$(cat "$tmp/requests")" = connect
grep -q 'connection not confirmed' "$LOG"
reset_case
outcome=fail
echo 1 > "$tmp/count"
if wifi_retry; then exit 1; fi
test "$(grep -c '^rm1096-boot=wifi-restart ' "$LOG")" = 4
grep -q 'wifi-exhausted' "$LOG"
reset_case
outcome=unavailable
wifi_retry
grep -q 'wifi-log-unavailable' "$LOG"
for scenario in healthy other generic reboot nonm; do
    reset_case
    outcome=$scenario
    echo 2 > "$tmp/count"
    if [ "$outcome" = nonm ]; then echo 1 > "$tmp/net/wlan0/carrier"; fi
    wifi_retry
    wifi_associate
    test "$(cat "$wifi_dev/state")" = running
    test "$(grep -c 'wifi-restart' "$LOG")" = 0
    if [ "$outcome" = nonm ]; then test ! -s "$tmp/requests"; fi
done
for link in hci0:41 hci1/hci1:12; do
    reset_case
    mkdir -p "$tmp/bluetooth/$link"
    echo 1 > "$tmp/count"
    rc=0
    wifi_retry || rc=$?
    test "$rc" = 2
    grep -q 'wifi-bt-active' "$LOG"
    test "$(cat "$tmp/waits")" = 6
done
reset_case
outcome=stale
echo 2 > "$tmp/count"
if wifi_retry; then exit 1; fi
test "$(grep -c 'wifi-restart' "$LOG")" = 1
grep -q 'wifi-stale' "$LOG"
reset_case
echo 1 > "$tmp/count"
cp -r "$wifi_dev" "$tmp/remoteproc/remoteproc1"
if wifi_retry; then exit 1; fi
grep -q 'wifi-ambiguous' "$LOG"
test "$(cat "$mss/state")" = offline
test "$(cat "$wifi_dev/state")" = running
echo 'PASS: Wi-Fi recovery, stale errors, bounded network request, early failures, ambiguous targets'
# Regular writes on a descriptor opened without O_APPEND previously overwrote
# the early grace and probe timestamps written through separate descriptors.
sed -n '/^: >"\$LOG"/,/^exec >>"\$LOG"/p' "$1" > "$tmp/log-start"
test -s "$tmp/log-start"
(
    . "$tmp/log-start"
    echo 'service started'
    boot_stamp wifi-grace
    echo 'another long service message after grace period ends'
    boot_stamp wifi-probe
)
grep -q '^rm1096-boot=wifi-grace ' "$LOG"
grep -q '^rm1096-boot=wifi-probe ' "$LOG"
echo 'PASS: interleaved startup messages keep both Wi-Fi timestamps'
# Check the two-error shortcut without sleeping or accessing sysfs.
dmesg() {
    echo '[ 15.00] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1.5 1.2'
    for n in 1 2; do
        echo 'wcn36xx: ERROR start rsp: len 144 status 38, raw 01'
        echo 'wcn36xx: ERROR Failed to start chip'
        case "$outcome" in
          single) break ;;
          separate) echo '[ 44.00] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1.5 1.2' ;;
        esac
    done
    if [ "$outcome" = healthy ]; then echo 'wcn36xx: firmware WLAN version ok'; fi
}
reset_case
rm -r "$tmp/remoteproc/remoteproc1"
wifi_grace
wifi_retry
test "$(paste -sd, "$tmp/waits")" = 1,1,1,1,3,4
test "$(grep -c 'wifi-restart' "$LOG")" = 1
for scenario in single separate healthy active; do
    reset_case
    outcome=$scenario
    if [ "$scenario" = active ]; then mkdir -p "$tmp/bluetooth/hci0:1"; fi
    wifi_grace
    test "$(wc -l < "$tmp/waits")" -eq 15
done
echo 'PASS: early recovery requires repeated status 38 in one firmware boot and an idle radio'

reset_case
outcome=held
if wifi_retry; then exit 1; fi
grep -q wifi-stop-unconfirmed "$LOG"
test "$(cat "$wifi_dev/state")" = running
test "$(paste -sd, "$tmp/waits")" = 1,3
test "$(grep -c 'Wi-Fi core restarted' "$LOG")" = 0
reset_case
wifi_wait_autoboot "$wifi_dev"
test ! -s "$tmp/waits"
echo offline > "$wifi_dev/state"
outcome=auto
wifi_wait_autoboot "$wifi_dev"
test "$(cat "$tmp/waits")" = 1
test "$(cat "$wifi_dev/state")" = running
reset_case
echo offline > "$wifi_dev/state"
wifi_wait_autoboot "$wifi_dev"
test "$(paste -sd, "$tmp/waits")" = 1,1,1,1
grep -q wifi-autoboot-timeout "$LOG"
reset_case
dmesg() {
    echo "[$(wc -l < "$tmp/waits")] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1.5 1.2"
    for n in 1 2; do
        echo 'wcn36xx: ERROR start rsp: len 144 status 38, raw 01'
        echo 'wcn36xx: ERROR Failed to start chip'
    done
}
if wifi_retry; then exit 1; fi
grep -q wifi-epoch-changed "$LOG"
test "$(cat "$wifi_dev/state")" = running
echo 'PASS: bounded autoboot, shared power reference, changed epoch'

# Replay the two WCNSS boots captured on a fresh RM-1096 card. The first
# failed three times. The second completed HAL START before a network joined.
reset_case
dmesg() {
    echo '[15.98] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1'
    for n in 1 2 3; do
        echo 'wcn36xx: ERROR start rsp: len 144 status 38, raw 01'
        echo 'wcn36xx: ERROR Failed to start chip'
    done
    if [ -f "$tmp/recovered" ]; then
        echo '[31.78] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1'
        echo '[33.73] wcn36xx: firmware WLAN version ok'
    fi
}
sleep() {
    echo "$1" >> "$tmp/waits"
    case "$1" in
        3) echo offline > "$wifi_dev/state" ;;
        4) echo running > "$wifi_dev/state"; touch "$tmp/recovered" ;;
        8)
            # Simulate a slow association. Audio must start before it finishes.
            for i in $(seq 1 100); do
                [ ! -f "$tmp/audio" ] || break
                command sleep 0.02
            done
            test -f "$tmp/audio" && touch "$tmp/overlap"
            ;;
    esac
}
adsp_start() { touch "$tmp/audio"; }
audio_defaults() { echo defaults >> "$LOG"; }
wifi_retry
test "$(paste -sd, "$tmp/waits")" = 1,3,4
grep -q wifi-hal-ready "$LOG"
wifi_finish
test -f "$tmp/overlap"
test "$(cat "$tmp/requests")" = connect
test "$(grep -c '^defaults$' "$LOG")" = 1
grep -q wifi-associate-async "$LOG"
test "$(cat "$mss/state")" = offline
if wifi_hal_ready '[31.78] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1'; then exit 1; fi
echo offline > "$wifi_dev/state"
if wifi_hal_ready; then exit 1; fi
reset_case
dmesg() {
    echo '[10] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1'
    echo 'wcn36xx: firmware WLAN version ok'
    echo '[20] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1'
}
if wifi_hal_ready; then exit 1; fi
dmesg() {
    echo '[10] qcom_wcnss_ctrl remoteproc0: WCNSS Version 1'
    echo 'wcn36xx: firmware WLAN version ok'
    echo 'wcn36xx: ERROR Failed to start chip'
}
if wifi_hal_ready; then exit 1; fi
dmesg() { return 1; }
sleep() { echo "wait-$1" >> "$LOG"; }
wifi_finish
test "$(head -1 "$LOG")" = wait-8
grep -q audio-request "$LOG"
if grep -q wifi-associate-async "$LOG"; then exit 1; fi
echo 'PASS: fresh HAL success overlaps association with audio, stale and missing evidence retain guards'
