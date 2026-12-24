#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
sed -n '/^modem_layout() (/,/^)/p; /^modem_backup_ready() (/,/^)/p' "$1" |
    sed 's/\[ -b "\$dev" \]/[ -f "$dev" ]/g;s|/sys/class/block/|$fixture/sys/|g;s|=/dev/|=$fixture/dev/|g' > "$fixture/functions"
. "$fixture/functions"
sync() { :; }
destdir=$fixture/copy
labels='MODEM_FS1 MODEM_FS2 MODEM_FSG MODEM_FSC'
disk=$fixture/mmcblk0
aliases=$fixture/dev/disk/by-partlabel
mkdir -p "$disk/device" "$fixture/sys" "$aliases"
echo 0 > "$disk/removable"
echo MMC > "$disk/device/type"
set -- modemst1 modemst2 fsg fsc
i=0
for l in $labels; do
    i=$((i+1))
    name=mmcblk0p$i
    mkdir "$disk/$name"
    echo "$i" > "$disk/$name/partition"
    echo "PARTNAME=$l" > "$disk/$name/uevent"
    echo 2 > "$disk/$name/size"
    ln -s "$disk/$name" "$fixture/sys/$name"
    dd if=/dev/zero of="$fixture/dev/$name" bs=512 count=2 2>/dev/null
    ln -s "../../$name" "$aliases/$1"
    ln -s "dev/$name" "$fixture/$l"
    shift
done
if modem_layout mainos >/dev/null; then exit 1; fi
mkdir "$disk/mmcblk0p5"
ln -s "$disk/mmcblk0p5" "$fixture/sys/mmcblk0p5"
echo 5 > "$disk/mmcblk0p5/partition"
echo PARTNAME=MainOS > "$disk/mmcblk0p5/uevent"
touch "$fixture/dev/mmcblk0p5"
devices=$(modem_layout partitions)
test "$(modem_layout mainos)" = "$devices
$fixture/dev/mmcblk0p5"
[ "$devices" = "$(modem_layout aliases)" ]
bad_layout() {
    if modem_layout aliases > /dev/null; then echo "unexpected layout: $1"; exit 1; fi
}
ln -sf ../../mmcblk0p2 "$aliases/modemst1"
bad_layout wrong-alias
rm "$aliases/modemst1"
bad_layout missing-alias
ln -s ../../mmcblk0p1 "$aliases/modemst1"
echo 1 > "$disk/removable"
bad_layout removable
echo 0 > "$disk/removable"
echo SD > "$disk/device/type"
bad_layout wrong-type
echo MMC > "$disk/device/type"
mkdir "$fixture/sys/sda1"
touch "$fixture/sys/sda1/partition"
echo PARTNAME=MODEM_FSC > "$fixture/sys/sda1/uevent"
bad_layout duplicate
echo PARTNAME=MainOS > "$fixture/sys/sda1/uevent"
if modem_layout mainos >/dev/null; then exit 1; fi
[ "$devices" = "$(modem_layout aliases)" ]
rm "$fixture/sys/sda1/partition"
mv "$fixture/dev/mmcblk0p4" "$fixture/other"
bad_layout missing-node
mv "$fixture/other" "$fixture/dev/mmcblk0p4"
[ "$devices" = "$(modem_layout aliases)" ]
echo 'RMTFS PASS: duplicate, removable, SD, missing device and wrong aliases blocked'
reject() {
    if modem_backup_ready "$destdir" $devices; then echo "unexpected success: $1"; exit 1; fi
    [ -z "$(find "$fixture" -maxdepth 1 -name 'copy.new.*')" ]
}
dd() { return 1; }
reject no-space
[ ! -e "$destdir" ]
dd() { command dd "$@" count=0; }
reject short-read
[ ! -e "$destdir" ]
unset -f dd
mv "$fixture/dev/mmcblk0p4" "$fixture/other"
reject last-partition-missing
[ ! -e "$destdir" ]
mv "$fixture/other" "$fixture/dev/mmcblk0p4"
modem_backup_ready "$destdir" $devices
for l in $labels; do cmp "$fixture/$l" "$destdir/$l.img"; done
printf X | dd of="$fixture/MODEM_FS1" conv=notrunc 2>/dev/null
reject same-length-different
if cmp -s "$fixture/MODEM_FS1" "$destdir/MODEM_FS1.img"; then exit 1; fi
cp "$destdir/MODEM_FS1.img" "$fixture/MODEM_FS1"
mv "$destdir/MODEM_FS2.img" "$fixture/original"
reject partial-existing
[ ! -e "$destdir/MODEM_FS2.img" ]
ln -s "$fixture/original" "$destdir/MODEM_FS2.img"
reject symlink
rm "$destdir/MODEM_FS2.img"
printf X > "$destdir/MODEM_FS2.img"
reject truncated-existing
[ "$(cat "$destdir/MODEM_FS2.img")" = X ]
echo 'Modem backup PASS: staging, errors, existing copies preserved'
