#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Use the upstream boot hooks and exactly the early drivers they expect.
set -euo pipefail
payload=$(realpath "$1")
stock=$(realpath "$2")
out=$(realpath -m "$3")
# Unpack only the initramfs from the pinned 0.6.46 image.
expected=06d27d765ad26a03c54c2f660ec82761194939df7b6c9ee83b89529f9ddd8bb7
if [[ $(sha256sum < "$stock" | cut -d' ' -f1) != "$expected" ]]; then
    echo "Expected the stock Cheip OS 0.6.46 initramfs" >&2
    exit 1
fi
release=$(cat "$payload/kernelrelease.txt")
[[ $release =~ ^6\.16\.12-[a-z0-9-]+$ && ! -e $out ]]
mods=$payload/lib/modules/$release
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
mkdir "$work/root"
cd "$work/root"
zstd -dq -c "$stock" | cpio --quiet -id --no-absolute-filenames --no-preserve-owner
mv usr/lib/modules/6.16.12 ../old
dest=usr/lib/modules/$release
find ../old -type f -name '*.ko*' -printf '%P\n' > ../early
test -s ../early
while read -r path; do install -Dm644 "$mods/$path" "$dest/$path"; done < ../early
for meta in modules.builtin modules.builtin.modinfo modules.order; do
    install -m644 "$mods/$meta" "$dest/"
done
depmod -b "$PWD" "$release"
while read -r name; do
    [[ -z $name ]] || modprobe -d "$PWD" -S "$release" --show-depends "$name"
done < usr/lib/modules/initramfs.load > ../deps
grep -Fq /msm/msm.ko.zst ../deps
find . -print0 | LC_ALL=C sort -z | cpio --null -o --format=newc --quiet --reproducible --owner root:root |
    zstd -T1 -10 -q -o "$out"
zstd -tq "$out"
