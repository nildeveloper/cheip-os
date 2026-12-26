# Lumia 640 XL RM-1096 · Development and builds / 开发与构建

[Device](../README.md) · [设备与安装](../README.zh-CN.md) · [Patches](PATCHES.md) · [补丁说明](PATCHES.zh-CN.md) · [Acceptance / 验收](TESTING.md) · [Workflow / 工作流](https://github.com/nildeveloper/cheip-os/blob/dev/microsoft-makepeace/.github/workflows/makepeace.yml)

## Scope · 目录分工

The upstream PR branch `devices/microsoft-makepeace` stages three boot files for
the [shared kernel](../README.md#install) after checking the input tree and boot entry. Merge those changes into
`dev/microsoft-makepeace`, which also provides the [board kernel](../kernel/README.md).
The RM-1096 board build and full image still require 0.6.46 for the extended tree, initramfs and image layout. The full image adds the desktop,
services, browser, Chinese support and CI. The local build below requires this branch.
For a standalone extended DTB, run `sh devices/microsoft-makepeace/build.sh dtb BASE.dtb OUT.dtb`.

设备分支校验卡上的设备树和启动项，为对应版本的公共内核生成三个启动文件。将这部分改动合入开发分支，保留开发分支的设备内核和配套模块。
RM-1096 专用内核和完整镜像仍按 0.6.46 的扩展设备树、initramfs 和分区布局进行校验。
下文的完整镜像构建仅适用于 `dev/microsoft-makepeace`。它复用设备内核和启动文件生成脚本，
在独立导出的源码中应用桌面、服务和浏览器补丁，生成词库并安装翻译。
按[贡献规范](../../../CONTRIBUTING.md)单独提交共享系统改动。构建产物和真机记录保存在仓库外。

| Path / 目录 | Purpose / 用途 |
| --- | --- |
| [kernel](../kernel/) · [build.sh](../build.sh) | Board kernel and DTB. 内核补丁按编号应用，校验设备树节点和属性。 |
| [build](../build/) | Source export and image assembly. 导出源码、准备系统文件、组装和回读镜像。 |
| [patches](../patches/) | Desktop, renderer, Maps, services, browser and language support. 构建时应用桌面、渲染、地图、服务、浏览器及中文补丁。 |
| [pkg/runtime](../pkg/runtime/) | ARM dependencies and helpers. 固定依赖版本，保留硬件辅助工具和服务优先级。 |
| [pkg/zh-CN](../pkg/zh-CN/) | Chinese catalog, input method and licenses. 简体中文翻译、离线拼音、字体校验及许可。 |
| [tests](../tests/) | Regression tests and a read-only report. 回归测试和真机只读采样。 |

## Current evidence · 实机结论

The phone observations below come from the earlier test card. Clean-image results are pending.
下表来自旧卡测试。新镜像仍需按[验收表](TESTING.md)复测。

| Area / 项目 | Evidence and next check / 证据和待验项 |
| --- | --- |
| Display / 显示 | Adreno, rotation, wake and all three top buttons worked. Recheck flicker and handle spacing. 旋转、唤醒和三个按钮可用，复测闪烁和亮度条重叠。 |
| Boot and Wi-Fi / 启动 | Stock 0.6.42 boot files also reproduced HAL status 38. In one warm-boot comparison association improved from 52.38 s to 35.86 s. 首次失败仍存在，需分开记录冷启动至桌面、无线关联耗时。 |
| Audio / 音频 | A2DP worked intermittently. Four reconnects did not establish Wi-Fi causation. 复测锁屏音抢占和杂音，PTA 试验保持关闭。 |
| Browser / 浏览器 | Replacing a damaged WebKit library fixed a minimal reproduction on the old card. 新卡使用上游库，复测网页加载、旋转和退桌面。 |
| Chinese / 中文 | Host translation and Pinyin tests passed. Check layout and persistence. 在设置中切换简体中文，检查横竖屏排版、拼音候选和重启后语言。 |
| Peripherals / 外设 | PN547 registered. [Both cameras](TESTING.md#camera-modules--双摄模组) delivered preview buffers and in-memory JPEGs on a test DTB. NFC tag reading and flash limits remain open. 专用测试树已取得前后摄预览帧和内存 JPEG，NFC 读卡与闪光灯限流仍待确认。 |
| Modem / 基带 | The MSM8926 driver can bind. Keep MSS offline. 蜂窝和卫星定位不可用，网络定位单独验证。 |
| Power / 电源 | Charging accuracy, suspend and OTA compatibility remain unverified. The discontinued dual-boot experiment is excluded. 充电读数、休眠和更新后能否保留适配仍待验证。双系统实验已停止，未纳入镜像。 |

## Manual CI · 手动构建

Ordinary branch pushes do not build images. The workflow runs on an explicit dispatch or a `makepeace-ci-*` tag. GitHub may hide the
dispatch button while the workflow exists only on a development branch. After publishing
the reviewed commit, check the remote SHA before tagging it. Enable Actions in the fork first.

普通分支推送不触发镜像构建。工作流仅在开发分支时可能没有运行按钮。待审核后的提交推送完成，
确认开发分支的远端提交号，再按需创建标签。以下两段命令分开执行。

```sh
git fetch https://github.com/nildeveloper/cheip-os.git refs/heads/dev/microsoft-makepeace
git log -1 --oneline FETCH_HEAD
```

```sh
git push https://github.com/nildeveloper/cheip-os.git "FETCH_HEAD:refs/tags/makepeace-ci-$(date -u +%Y%m%d-%H%M%S)"
```

In [Actions](https://github.com/nildeveloper/cheip-os/actions), download
`makepeace-rm1096-sd-<run>` within 14 days. Check the commit and model in
`build-info.json` before [writing a spare card](../README.md#full-development-image).
下载[完整开发镜像](../README.zh-CN.md#完整开发镜像)，核对型号、提交号和校验值。`makepeace-kernel` 只用于中间步骤。
工作流不发布 Release 或 OTA，刷卡时不要叠加旧版安装包。

## Local build · 本地构建

Use a full checkout with upstream commit `7dc9c942ef3161aa9e0b77b3aaf0bda952501049`.
Use Ubuntu 24.04 and stable Rust. Install these host dependencies first. The sysroot script also uses sudo.
从完整仓库根目录执行。宿主工具及 Alpine edge 依赖会变化，校验失败时需重新审核来源。

```bash
set -euo pipefail
sudo apt-get update
sudo apt-get install -y bc bison clang flex kmod libelf-dev libssl-dev lld llvm pahole zstd \
    cpio device-tree-compiler e2fsprogs fontconfig patchelf python3-fonttools python3-libfdt \
    python3-polib python3-pip build-essential git curl patch xz-utils file
w=$(mktemp -d)
d=devices/microsoft-makepeace
s="$d/build"
python3 -m pip install --no-deps --require-hashes --target "$w/lexicon" -r "$d/pkg/zh-CN/requirements.txt"
export PYTHONPATH="$w/lexicon:/usr/lib/python3/dist-packages"
rustup target add armv7-unknown-linux-musleabihf
bash "$s/prepare.sh" "$w/prepared"
bash "$s/check.sh" "$w/prepared/source"
bash "$d/pkg/zh-CN/test.sh" "$PWD" "$w/prepared/rootfs/usr/share/fonts/cheip-zh/NotoSansSC.ttf"
bash "$d/build.sh" kernel "$w/kernel"
sh scripts/cross-sysroot.sh "$w/sysroot"
CARGO_BUILD_JOBS=2 bash "$s/build-shell.sh" "$w/prepared/source" "$w/sysroot" "$w/cheip-shell"
curl -fLsS --retry 3 https://github.com/cheipstudio-cmyk/cheip-os/releases/download/v0.6.46/dist-qcom-msm8226.img.xz -o "$w/base.img.xz"
bash "$s/image.sh" "$w/base.img.xz" "$w/prepared" "$w/cheip-shell" "$w/kernel/payload" "$w/dist"
echo "$w/dist"
```

The build verifies the base image, font and FemtoVG 0.28.0 crate by SHA-256.
[prepare-femtovg.py](../build/prepare-femtovg.py) reads the Cargo cache or downloads the pinned crate from crates.io and patches only the exported copy.
渲染库优先读取 Cargo 缓存，缺失时下载。补丁只写入导出目录，重试构建时请重新导出源码。可在编译后运行 [ARMv7 回归测试](TESTING.md#atlas-armv7)。 Both DTBs, the active extlinux entry,
the early modules and both filesystems are checked during assembly.
镜像基于上游原始分区，不读取旧卡、原厂固件或个人校准数据。启动参数保留 `cheip.off=modem`。
可向 `prepare.sh` 追加本地字体路径。词库由 jieba 0.42.1 和 pypinyin 0.55.0 在构建时生成并校验，手机端可离线使用。

### CPU parking addresses · 多核启动地址

Ubuntu 24.04's `dtc` 1.7.0 renders the CPU 1–3 release addresses as strings with ambiguous
octal escapes. [makepeace.dtsi](../kernel/makepeace.dtsi) writes the stock values as 32-bit
cells. [The board checks](../build/checks.py) compare them with the pinned input DTB.

Ubuntu 24.04 的 `dtc` 1.7.0 会把 CPU 1～3 的 `cpu-release-addr` 反编译成字符串，
再次编译时八进制转义会吞掉相邻数字。设备树显式保留原版的三个 32 位地址。
更换编译器时，应核对三个地址和完整设备树指纹，保留对截断地址的拒绝测试。
