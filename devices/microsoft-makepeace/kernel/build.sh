#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build in a fresh directory outside the repository, without editing the shared kernel.
set -euo pipefail
d=$(realpath "$(dirname "$0")/..")
base=$(realpath "$d/../../kernel")
work=$(realpath -m "${1:?new build directory}")
mkdir "$work"
cd "$work"
pin=57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8
git init -q upstream
git -C upstream fetch --depth=1 https://github.com/msm8226-mainline/linux.git refs/tags/v6.16.12-msm8226-u2
test "$(git -C upstream rev-parse 'FETCH_HEAD^{commit}')" = "$pin"
mkdir linux out payload
git -C upstream archive "$pin" | tar xf - -C linux
# Apply the shared Lumia patches first, then the numbered RM-1096 series.
export LC_ALL=C
for patch in "$base"/0*.patch; do
    echo "Applying ${patch##*/}"
    patch -d linux --batch --forward --no-backup-if-mismatch -p1 < "$patch"
done
# The numbered device series must apply without fuzzy context matching.
for patch in "$d"/kernel/0*.patch; do
    echo "Applying Makepeace ${patch##*/}"
    (cd linux && GIT_CEILING_DIRECTORIES="$work" git apply --whitespace=error "$patch")
done
export ARCH=arm LLVM=1 LOCALVERSION=''
export KBUILD_BUILD_USER=cheip KBUILD_BUILD_HOST=makepeace KBUILD_BUILD_VERSION=1
cd linux
scripts/kconfig/merge_config.sh -m -O "$work/out" "$base/config-msm8226-pmos" \
    "$base/cheip-audio.config" "$d/kernel/config-additions"
build() { make -j"${JOBS:-$(nproc)}" O="$work/out" "$@"; }
build olddefconfig
for option in PM_DEVFREQ=y DEVFREQ_GOV_SIMPLE_ONDEMAND=y DEVFREQ_THERMAL=y \
    BMC150_ACCEL_I2C=m CHARGER_QCOM_SMBB=y DMA_CMA=y TRACEPOINTS=y \
    RMI4_F1A=y VIDEO_QCOM_CAMSS=m VIDEO_CCS=m VIDEO_IMX214=m I2C_MUX_MAKEPEACE=m QCOM_SPMI_IADC=m WCN36XX=m \
    NFC_NXP_NCI_I2C=m BACKLIGHT_QCOM_WLED=y LEDS_QCOM_FLASH=y SND_SOC_WCD9306=m \
    MODULE_COMPRESS_ZSTD=y MODULE_SIG_ALL=y; do
    grep -Fx "CONFIG_$option" "$work/out/.config"
done
build zImage modules
release=$(cat "$work/out/include/config/kernel.release")
test "$release" = 6.16.12-makepeace
grep -qw park_boot_secondary "$work/out/System.map"
cp -r "$base/q6voice" "$work/voice"
build M="$work/voice" modules
dest=$work/payload
build modules_install INSTALL_MOD_PATH="$dest" INSTALL_MOD_STRIP=1
build M="$work/voice" modules_install INSTALL_MOD_PATH="$dest" INSTALL_MOD_DIR=extra/cheip \
    CONFIG_MODULE_SIG_KEY="$work/out/certs/signing_key.pem" INSTALL_MOD_STRIP=1
mods=$dest/lib/modules/$release
for name in q6cvs q6mvm q6voice q6voice-common q6cvp q6voice-dai; do
    zstd -dq --rm "$mods/extra/cheip/$name.ko.zst"
done
for link in "$mods/build" "$mods/source"; do
    if [[ -L $link ]]; then unlink "$link"; fi
done
depmod -b "$dest" "$release"
for module in wcn36xx snd-soc-wcd9306 q6voice qcom-camss ccs imx214 makepeace-camera nxp-nci_i2c \
        bmc150_accel_i2c qcom-spmi-iadc; do
    test "$(modinfo -b "$dest" -k "$release" -F vermagic "$module" | cut -d' ' -f1)" = "$release"
    test -n "$(modinfo -b "$dest" -k "$release" -F signer "$module")"
done
cp "$work/out/arch/arm/boot/zImage" "$dest/vmlinuz"
cp "$work/out/.config" "$dest/kernel.config"
echo "$release" > "$dest/kernelrelease.txt"
# Bind the kernel to every module and depmod index staged with it.
(
    cd "$dest"
    find vmlinuz kernel.config kernelrelease.txt lib -type f -print0 |
        sort -z | xargs -0 sha256sum > SHA256SUMS
)
