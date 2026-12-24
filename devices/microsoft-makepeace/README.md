# Lumia 640 XL LTE Dual SIM (RM-1096)

[简体中文](README.zh-CN.md) · [Patch guide](docs/PATCHES.md) · [Build a microSD image](docs/BUILD.md) · [Test a fresh card](docs/TESTING.md)

Maintainer [nildeveloper](https://github.com/nildeveloper) · Port under test · MSM8926 · ARMv7 · 1 GB

This port targets RM-1096 only. Other Makepeace variants need separate board checks.
Earlier phone tests covered microSD boot, touch, display, GPU, rotation, wake,
USB networking, speaker audio and Bluetooth. Wi-Fi can take a long time to
associate after HAL status 38. Bluetooth audio can crackle. The clean image
still needs a fresh-card test.

The accelerometer is a BMA250E at 0x18. WLAN interrupts 145 and 146 are
level high. The modem uses the MSM8926 MSS binding without the external BHS
property. Keep `cheip.off=modem` on the boot command line. Calls, SMS,
mobile data, satellite positioning, camera and torch are unavailable.
The NFC controller registered, but a tag read is unconfirmed.

## Build

Use the Cheip OS 0.6.46 tree. The kernel build applies the shared Lumia series
followed by the numbered patches in [kernel](kernel/). Use an ARM-capable
LLVM toolchain, Linux kernel build dependencies, kmod and zstd. The board
step needs dtc and Python libfdt. It accepts only the original Makepeace DTB
from the 0.6.46 boot partition and checks every resulting property.

```sh
d=devices/microsoft-makepeace
bash "$d/build.sh" kernel /tmp/makepeace-build
bash "$d/build.sh" dtb /path/to/qcom-msm8226-microsoft-makepeace.dtb /tmp/rm1096.dtb
```

These steps produce the kernel payload and board tree. A complete microSD
image must pair them with matching modules, initramfs and the shared system.

## Install

1. Start with working Lumia microSD boot. Keep your old card and back up your data.
2. Verify a complete RM-1096 image with `sha256sum -c SHA256SUMS` or
   `shasum -a 256 -c SHA256SUMS` on macOS. Write the verified image to a
   spare card in Etcher. **Writing erases the selected disk.**
3. Verify and eject the card. Insert it with power off, exit installer debug
   mode and boot. Change the password after setup. To revert, power off
   and reinsert the previous card. Leave internal storage alone.
