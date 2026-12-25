#!/bin/bash
# Rebuild a private ARM bundle from the exact Alpine archives.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
cache=$(realpath "$1")
dest=$(realpath -m "$2")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
while read -r digest repo name; do
    printf '%s  %s\n' "$digest" "$cache/$name" | sha256sum -c -
    tar --warning=no-unknown-keyword -xzf "$cache/$name" --no-same-owner -C "$tmp" usr
done < "$here/armv7.lock"
cd "$tmp"
mkdir -p "$dest"
for file in usr/bin/qrtr-lookup usr/lib/gstreamer-1.0/libgstlibcamera.so usr/lib/libcamera.so.0.8 usr/lib/libcamera-base.so.0.8 usr/lib/libyaml-0.so.2 usr/lib/libpisp.so.1 \
    usr/lib/libcamera/ipa/ipa_softisp.so{,.sign} usr/libexec/libcamera/softisp_ipa_proxy \
    usr/share/libcamera/ipa/softisp/uncalibrated.yaml; do
    cp -L --parents "$file" "$dest"
done
cd "$dest"
# Private library search, no global loader changes or LD_LIBRARY_PATH on a capability binary.
for f in usr/lib/gstreamer-1.0/libgstlibcamera.so usr/libexec/libcamera/softisp_ipa_proxy; do
    patchelf --set-rpath "/usr/lib/cheip/makepeace/lib" "$f"
done
chmod -R a+rX .
