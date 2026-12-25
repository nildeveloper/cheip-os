#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Stage the fork profile in the normal system paths. No installer or backup tree.
set -euo pipefail
runtime=$(realpath "$(dirname "$0")/../pkg/runtime")
prepared=$(realpath "$1")
shell=$(realpath "$2")
payload=$(realpath "$3")
cache=$(realpath "$4")
dest=$(realpath -m "$5")
src=$prepared/source
lib=$dest/usr/libexec/cheip
release=$(cat "$payload/kernelrelease.txt")
[[ $release =~ ^6\.16\.12-[a-z0-9-]+$ ]]
file "$shell" | grep -q 'ELF 32-bit.*ARM'
mkdir "$dest"
cp -r "$prepared/rootfs/." "$dest/"
install -Dm755 "$shell" "$dest/usr/bin/cheip-shell"
install -m755 "$src/system/cheip-web/cheip-web" "$dest/usr/bin/cheip-web"
install -d "$lib" "$dest/usr/lib/modules" "$dest/var/lib/cheip"
install -m755 "$src/system/"{cheip-helper,cheip-firmware} "$lib/"
# The default binary is built with FemtoVG. Use the upstream renderer selector
# and crash fallback instead of installing a trial service or scanning a binary.
install -m755 "$src/system/cheip-session" "$lib/"
echo femtovg > "$dest/var/lib/cheip/renderer"
install -m644 "$runtime/"{modem-check,rm1096-gnss}.py "$runtime/modem-references.json" "$lib/"
cp -r "$payload/lib/modules/$release" "$dest/usr/lib/modules/"
priv=/usr/lib/cheip/makepeace
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
bash "$runtime/stage.sh" "$cache" "$tmp/runtime"
install -m755 "$tmp/runtime/usr/bin/qrtr-lookup" "$dest/usr/bin/"
install -d "$dest$priv"
cp -r "$tmp/runtime/usr/"{lib,libexec,share} "$dest$priv/"
cat > "$dest/var/lib/cheip/shell.env" <<'ENV'
export CHEIP_BATTERY_CAPACITY_MAH="${CHEIP_BATTERY_CAPACITY_MAH:-3000}"
export CHEIP_SHELL_BOOT_TIMING=1
export GST_PLUGIN_PATH_1_0="/usr/lib/cheip/makepeace/lib/gstreamer-1.0${GST_PLUGIN_PATH_1_0:+:$GST_PLUGIN_PATH_1_0}"
export LIBCAMERA_IPA_MODULE_PATH=/usr/lib/cheip/makepeace/lib/libcamera/ipa
export LIBCAMERA_IPA_CONFIG_PATH=/usr/lib/cheip/makepeace/share/libcamera/ipa
export LIBCAMERA_IPA_PROXY_PATH=/usr/lib/cheip/makepeace/libexec/libcamera
ENV
install -d "$dest/etc/init.d"
sed "s/@KERNELRELEASE@/$release/g" "$runtime/protect-services" > "$lib/protect-services"
sed "s/@KERNELRELEASE@/$release/g" "$runtime/makepeace-memory" > "$dest/etc/init.d/makepeace-memory"
chmod 755 "$lib/protect-services" "$dest/etc/init.d/makepeace-memory"
printf 'microsoft-makepeace\nRM-1096\n%s\n%s\n' "$(cat "$src/RELEASE")" "$release" > "$dest/etc/cheip-makepeace"
