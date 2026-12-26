# RM-1096 kernel · 设备内核

[Device](../README.md) · [设备说明](../README.zh-CN.md) · [Install](#install) · [验证](#verification--验证)

This optional build pairs Linux `6.16.12-makepeace` with the **unmodified
Cheip OS 0.6.46 userspace**. The default two-argument card build keeps the
shared kernel. Use a separate fresh card for this test. Keep the working
card and the phone's SD bootloader unchanged.

专用内核搭配上游 0.6.46 公共系统。默认双参数制卡命令仍保留公共内核。
测试本目录补丁时另备新卡，保留可用的旧卡和原有手机引导。

## Source and config · 源码与配置

[build.sh](build.sh) checks out [v6.16.12-msm8226-u2](https://github.com/msm8226-mainline/linux/commit/57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8)
at a fixed commit. It applies the [shared Lumia series](../../../kernel/)
before the device series in filename order. The two directories have
independent numbering. The shared WCD9306 driver must exist before 0001.

配置合并顺序为 [MSM8226 基础配置](../../../kernel/config-msm8226-pmos)、
[公共音频配置](../../../kernel/cheip-audio.config)、[设备增量](config-additions)。
构建检查最终配置、辅助 CPU 启动支持、模块版本及签名字段。
模块使用本次内核的构建密钥，勿混用不同构建的模块或发布私钥。

[board.py](board.py) applies [makepeace.dtsi](makepeace.dtsi) to the pinned
stock DTB. It verifies the complete property set, WLAN IRQs, MSS binding and
disabled CAMSS. The overlay preserves all three secondary CPU parking
addresses as 32-bit cells. [initramfs.sh](initramfs.sh) repacks the verified
stock archive with the matching early drivers and checks module dependencies.

扩展设备树还描述 PM8226 背光和闪光灯、PN547、光传感器及 GPU 散热接口。
设备树节点只描述硬件。NFC 读卡、自动亮度和 GPU 频率变化需要分别实测。
CCI 已描述并启用，CAMSS 保持关闭。保留 `cheip.off=modem`。

## Patch series · 补丁索引

Each patch header records its rationale and test scope. Compile and staging
checks do not establish that hardware works. 未验证的硬件能力不计入可用功能。

| Patch | Purpose and limits | 作用与验证边界 |
| --- | --- | --- |
| [0001](0001-audio-wcd9306.patch) | Gate TX3/TX4 on WCD9306 decimators. | 录音路由按编解码器区分，麦克风和扬声器分开测。 |
| [0002](0002-camss-dma.patch) | Use one contiguous DMA range per plane. | 每个图像平面使用连续缓冲区，供 0004 使用。 |
| [0003](0003-camss-vfe41.patch) | Set VFE frame write bounds. | 按行跨度和高度限制写入范围，待实测。 |
| [0004](0004-camss-arm32.patch) | Allow the contiguous DMA path on ARM32. | 允许 ARMv7 构建 CAMSS 模块。 |
| [0005](0005-camss-msm8226.patch) | Add MSM8226 resources based on MSM8916. | 资源映射尚待核实，保留禁用状态。 |
| [0006](0006-wled-settings.patch) | Inspect PM8226 WLED settings. | 只读灯串与限流配置，供 0016 使用。 |
| [0007](0007-iadc-current.patch) | Preserve signed current and microamp precision. | 插拔 USB 对比电流符号与量级，电量估算另测。 |
| [0008](0008-kxcjk-read-error.patch) | Report the old Kionix probe error code. | 旧节点诊断。RM-1096 使用 BMA250E，此路径不参与旋转。 |
| [0009](0009-pm8226-flash-id.patch) | Identify the PM8226 flash block without enabling it. | 只读外设类型，不注册可点灯的 LED。 |
| [0010](0010-adreno-a3xx.patch) | Trace A3xx busy cycles, clock and selector. | 按需追踪，不改计数器设置，不代表帧率提升。 |
| [0011](0011-ccs-sizes.patch) | Enumerate the active pixel array size. | 按当前格式报告尺寸，配合 0015。 |
| [0012](0012-flash-controls.patch) | Read control fields after 0009 identifies the block. | 寄存器读数不能证明安全点灯电流。 |
| [0013](0013-pm8226-supply.patch) | Report SMBB supply and thermal state. | 只读供电与温度状态，不开启升压。 |
| [0014](0014-camss-stream.patch) | Balance stream and power references. | 两路 CSID 共享 VFE，异常回退待实测。 |
| [0015](0015-ccs-core.patch) | Initialise CCS pixel array and binner formats. | 初始化像素阵列和合并器状态，尚未验证出帧。 |
| [0016](0016-wled-pm8226.patch) | Expose power control for an already lit panel. | 背光开关和亮度调节分开验收，公共桌面能否控制开关待测。 |
| [0017](0017-msm8226-camera-mclk.patch) | Restore the stock 9.6 MHz MCLK option on MSM8226. | 两路相机可选 XO 二分频，已在两路读回 9.6 MHz。 |
| [0018](0018-imx214-xclk.patch) | Use 9.6 MHz and 2×2 binning on IMX214. | 后摄调整 PLL，读取 4160×3120 区域并合并输出 2080×1560。 控制器匹配后设置焦点，断电前归位。 |
| [0019](0019-makepeace-camera-mux.patch) | Isolate the two sensors sharing CCI0 address 0x10. | 通过互斥供电隔离同地址模组。 |
| [0020](0020-camera-ccs-output.patch) | Use CCS output timing and propagate crops. | 根据 CCS 输出端确定链路时钟，同步裁切尺寸。 修正首次曝光和模拟增益步长。 |

## Install

Start with the verified **fresh** 0.6.46 card from step 1 of the
[stock install](../README.md#install). Stop before copying any boot files.
On Linux, mount both card partitions and check the mount points with
`lsblk -f`. Build as an ordinary user from the repository root. Ubuntu
24.04 packages and example commands follow.

按[公共镜像安装步骤](../README.zh-CN.md#安装和回退)第 1 步写入新卡，先不要替换启动文件。
在 Linux 挂载同一张卡的两个分区，核对挂载点。构建目录放在仓库外，
请按实际路径修改下方两个挂载点。生成文件期间不会写卡。

```sh
sudo apt-get install build-essential git patch bc bison flex clang llvm lld \
    libelf-dev libssl-dev kmod pahole zstd cpio device-tree-compiler python3-libfdt
```

```sh
set -eu
d=devices/microsoft-makepeace
work=$(mktemp -d)
boot="/media/$USER/pmOS_boot"
root="/media/$USER/pmOS_root"
mountpoint -q "$boot"
mountpoint -q "$root"
test -d "$root/usr/lib/modules/6.16.12"
test ! -e "$root/usr/lib/modules/6.16.12-makepeace"
sh "$d/build.sh" kernel "$work/linux"
payload=$work/linux/payload
sh "$d/build.sh" "$boot" "$work/boot" "$payload"
```

Check the paths once more before writing. Install the modules first and
extlinux last. If any check fails, stop and prepare a fresh card.
确认两个挂载点属于备用卡。先装模块，最后写引导配置。任何步骤报错都应停止，
重新准备备用卡，避免内核和模块混用。

```sh
set -eu
mountpoint -q "$boot"
mountpoint -q "$root"
mods=usr/lib/modules/6.16.12-makepeace
test ! -e "$root/$mods"
(cd "$payload" && sha256sum --quiet --strict -c SHA256SUMS)
sudo cp -R "$payload/lib/modules/6.16.12-makepeace" "$root/usr/lib/modules/"
sudo diff -qr "$payload/lib/modules/6.16.12-makepeace" "$root/$mods"
for file in qcom-msm8226-microsoft-makepeace.dtb \
            xl/qcom-msm8226-microsoft-makepeace.dtb initramfs vmlinuz extlinux/extlinux.conf; do
    sudo install -m 0644 "$work/boot/$file" "$boot/$file"
    cmp "$work/boot/$file" "$boot/$file"
done
sync
```

Safely eject both partitions. Power off before inserting or swapping cards.
To roll back, put the original card back. 安全弹出两个分区，关机换卡。回退时换回原卡。

## Verification · 验证

Record the commit, kernel version and card used for each test. On the phone
check `uname -r` for `6.16.12-makepeace`, `/sys/devices/system/cpu/online`
for `0-3`, and `/proc/cmdline` for `cheip.off=modem`. Look for
`/sys/class/backlight/pm8226-wled-power` and the BMA IIO device.
Use the [camera test DTB](../docs/TESTING.md#camera-modules--双摄模组) only for isolated camera tests. Keep the modem disabled. Do not force flash power.

分别记录公共内核卡和设备内核卡的提交、内核版本和启动时间。检查四核、触控、
USB 网络、Wi-Fi、旋转、熄屏与唤醒、录音和播放。单独记录蓝牙杂音与 NFC 读卡。
不要强启相机、基带或手电。提交实机报告前删除个人信息。
