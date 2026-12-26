# Fresh-card acceptance · 新卡统一验收

[Patch guide](PATCHES.md) · [补丁说明与排查索引](PATCHES.zh-CN.md) · [Build / 构建](BUILD.md)

Record the build commit, image SHA-256 and exact RM number. Mark each result **pass, fail, blocked or untested**. Leave anything unobserved untested. Compare the old and new cards with the same supply, AP, track and headset. Keep an untouched copy of the old card.

记录构建提交、镜像摘要和 RM 型号。每项标记为**通过、失败、受阻、未测**。新旧卡对照时使用相同供电、接入点、曲目和耳机。原卡保留，不叠加补丁。

| Test · 项目 | Evidence · 通过条件与记录 |
| --- | --- |
| 1. First boot · 首次启动 | Complete setup and change the password. Record first boot separately from two ordinary restarts and one powered-off start. 首次启动单列。另做两次重启、一次关机后开机，分别记录按键至动画、桌面首次可滑动、联网、出声的时间。 |
| 2. Board · 板级 | Expect `6.16.12-makepeace`, `qcom,msm8926-mss-pil`, no ext-bhs property and offline MSS. WLAN IRQ cells must be `000000000000009100000004000000000000009200000004`. 任一不符先记录并暂停外设试验。不要手工打开基带。 |
| 3. Display · 屏幕 | Test both shade levels and the three buttons, brightness, flicker, rotation, screen-off and wake. 测通知栏两级、编辑/电源/设置、亮度条及横线、闪烁、四向旋转、彻底熄屏和唤醒。 |
| 4. Audio · 蓝牙 | Play a local track on speaker then A2DP. Hold still for 30 s, scroll for 15 s, lock and wake with lock sounds enabled, then repeat with sounds disabled. Disconnect and reconnect once. 记录实际出声端、杂音时间、是否暂停或重播、重连结果及当时 Wi-Fi 状态。 |
| 5. Web and Chinese · 浏览器与中文 | Open local HTML and a public page, type Pinyin, rotate and return. Test candidate paging, deletion, English switching and reboot persistence. 检查浏览器是否退桌面、字形缺失、候选翻页、退格、切英文及重启保留。 |
| 6. Peripherals · 外设 | Check charging indication, USB network, buttons and a non-payment NFC tag if available. 记录相机、手电和定位入口的反馈。区分 NFC 枚举与读卡、网络位置与卫星定位。未确认供电前不得手动点灯或强启相机。 |

From the checked-out fork, after USB SSH login is available, capture a summary on the computer. It reads device-tree properties, service markers and counts. It does not activate radios. Missing kernel log access is reported. Review before sharing.

USB SSH 可用后，从仓库根目录运行。脚本只读设备树、服务标记与计数，不主动启用外设。若无权读取内核日志，会标为不可用。分享前检查内容，勿附原厂分区、身份标识或口令。

```sh
ssh cheip@172.16.42.1 sh -s < devices/microsoft-makepeace/tests/report.sh > "$HOME/makepeace-boot.txt"
```

Compare `phase=first-frame`, `first-wlan-ready-s`, `first-association-s` and `audio-request` on the same boot. A first frame does not establish responsiveness. For the recovery path, check for `wifi-hal-ready` and `wifi-associate-async`. If an AP is unavailable, verify that audio can start before association. Check actual playback separately. Missing timestamps are unknown.

用同一次启动的首帧、无线固件就绪、首次关联和音频请求时间作对照。首帧出现后另测触控响应。无线恢复时检查 `wifi-hal-ready` 和 `wifi-associate-async`。没有可用热点时，确认音频可以先启动，再实际试听。缺失的时间点记为未知。

### Camera baseline · 相机基线

Use the same report. On build #2, `camss=disabled` and `cci-adapters=1 clients=0 bound=0` mean the controller registered without clients. Both L19 views reported 2,850,000 µV configured. L19 and LVS1 were disabled with zero users. Keep the RPM and SPMI readings separate. A synthetic NV12 preview passed three 1280×960 RGBA buffers through `videoconvertscale` and `appsink`. This baseline uses no physical sensor.

同一份报告已包含相机。构建 #2 的 CCI 控制器已注册，客户端为零，CAMSS 关闭。RPM 与 SPMI 各自报告 L19 配置为 2.85 V，L19 和 LVS1 都关闭且无用户。只统计已注册设备，不扫描总线。合成画面转换通过 3 帧，每帧 4,915,200 字节。后续将 CSID 测试图、模组身份和真实画面分开验收，记录停止后电源是否回到基线。详见[供电与识别依据](PATCHES.zh-CN.md#相机与手电筒)。

An isolated test boot on RM-1096 used the build #2 kernel with CAMSS enabled and both unconnected receiver endpoints disabled. Each test dequeued four buffers from one path at a time. CRC32 values cover the complete buffer. Both paths reopened and reproduced both UYVY patterns. This exercises CSID, ISPIF, VFE and DMA without a sensor or external MIPI input.

RM-1096 单独测试启动时仅开启 CAMSS，禁用两个未连接的接收端点。构建 #2 内核可注册 9 个子设备和 3 个视频节点。两路分开运行，每组 4 帧，CRC32 覆盖完整缓冲区。两路互换 UYVY 图案后均可再次采集。此项验证不涉及传感器或外部 MIPI 输入。

| Path · 通路 | Format · 格式 | Pattern · 图案 | Bytes/frame · 每帧字节 | CRC32 |
| --- | --- | --- | --- | --- |
| CSID0 → ISPIF0 → RDI0 and CSID1 → ISPIF1 → RDI1 | 640×480 UYVY | Incrementing · 递增 | 614400 | `c40b9781` |
| Both, sequential · 两路轮流 | 640×480 UYVY | 55 aa | 614400 | `7fbc72da` |
| CSID0 → ISPIF0 → RDI0 | 1280×960 packed RAW10 | 55 aa | 1536000 | `9710bdba` |
| CSID1 → ISPIF1 → RDI1 | 1280×960 packed RAW12 | 55 aa | 1843200 | `c13ca637` |

If the phone fails to boot, power off, return to the original card and keep the failed card for readback. Capture the last visible boot stage and the bootloader's last Linux log separately. Empty logs do not prove that the kernel never ran.

若无法启动，关机换回原卡，保留故障卡供回读。记录最后可见阶段及引导器上次 Linux 日志。空日志无法单独证明内核没有运行。

### Camera modules · 双摄模组

The optional configuration is specific to the tested **RM-1096**. It needs
the device kernel with patches 0017–0020 and matching modules. Keep the
normal boot entry available. From the repository root, use the original
0.6.46 Makepeace DTB as input.

仅适用于本次测试的 **RM-1096**，需要包含 0017–0020 的设备内核与配套模块。
保留原启动项。以下命令在仓库根目录运行，输入为原版 0.6.46 设备树。

```sh
sh devices/microsoft-makepeace/build.sh camera-dtb "$stock" camera.dtb
```

This builds only a DTB. The regular `dtb` command and SD image keep CAMSS
disabled. Never use this test DTB with the common release kernel or infer
the camera wiring of other 640 XL variants from this unit.

该命令只生成测试设备树。普通 `dtb` 和 SD 镜像仍关闭 CAMSS。
不要与公共发行内核混用，也不能据此推断其他 640 XL 版本的接线。

| Position · 位置 | CCI0 | Module · 模组 | Sensor · 传感器 | Clock and enable · 时钟与使能 | Test · 实测 |
| --- | --- | --- | --- | --- | --- |
| Rear · 后摄 | 0x10 | 0xAD17 | 0x0214 IMX214 | MCLK0 9.6 MHz, GPIO36 | 2080×1560 RAW10, 2600 bytes per line · 2×2 合并，行距 2600 字节 |
| Front · 前摄 | 0x10 | 0x2140 | 0x03BB SMIA++ | MCLK1 9.6 MHz, GPIO35 | 2592×1944 active, 2600×1944 RAW10 on wire, 6,329,664 bytes per frame · 每行包含 8 个填充像素 |

Both devices share an address. They must never be powered for streaming
together. Separate power cycles gave repeatable IDs after CCI suspended.
Fast reopen with CCI active produced queue timeouts. The second mux revision
bound both drivers automatically after reboot. The two reported clock rates
come from the kernel. No electrical measurement was made.

两颗芯片共用同一地址，必须互斥使用。等待 CCI 休眠后可重复读取 ID，控制器
仍活跃时快速重新上电会出现队列超时。第二版互斥驱动重启后自动绑定两路。
时钟频率来自内核报告，未使用仪器测量。

1. Run `sh tests/report.sh` from the device directory on the phone. Expect
   one physical CCI adapter, rear `imx214`, front `ccs`, two CSIDs and three
   capture nodes. Logical mux bus numbers can change. Zero direct clients
   on the parent adapter is normal. 先检查两路驱动及节点，父总线无直接客户端属正常。
2. If gst-device-monitor-1.0 is installed, load `. /var/lib/cheip/shell.env` and run
   `timeout 8 gst-device-monitor-1.0 Video/Source`. Expect both camera paths
   under `/base/camera-mux/i2c-mux/`. Enumeration alone does not prove
   streaming. 普通用户载入桌面环境变量并枚举两路，枚举成功仅代表发现设备。
3. With the Camera app closed, run `sh tests/camera-preview.sh rear` as
   the desktop user. The helper pulls six RGBA buffers without saving or
   printing any image data. Run `sh tests/camera-preview.sh front` separately.
   关闭相机应用，用桌面用户分别运行脚本。每次只验证一路，采样不保存画面。
   Use `sh tests/camera-preview.sh rear jpeg` and `sh tests/camera-preview.sh front jpeg`
   for three in-memory JPEGs each. Check the markers and test the app separately.
   The preview test reports the first eight frames separately and checks for black
   frames. Run it in good light. The script never writes image files.

   两路分别追加 `jpeg` 参数可验证三帧内存编码及头尾标记。预览单列前八帧的黑帧数，
   在明亮环境下检查后六帧的 RGB 采样。此测试不写相册。
4. Test one camera at a time. Check frame count, dimensions, timestamp
   progression, exposure response and a second open. Verify both supplies
   return to zero users after closing. Check for CCI timeouts, RDI overflow
   and VFE SOF errors before testing preview, a saved photo and lens switching.
   分别验证真实帧、明暗变化、重复开启及关闭后供电释放，再验预览、保存和切换。
   如有超时或溢出先停止本轮，保留日志。不要用地址扫描或强制写寄存器代替验证。

#### Rear preview · 后摄预览

On the same 1080p path, reopening after a front timeout produced RDI0
overflows at 80 MHz. With the 200 MHz VFE floor, four buffers before and
twelve after that switch passed without overflow. The default EGL debayer
then failed and libcamera aborted on outstanding requests at stop.
With `LIBCAMERA_SOFTISP_MODE=cpu`, appsink received six 1280×960 RGBA
buffers of 4,915,200 bytes each and three 1904×1072 buffers of 8,164,352
bytes each. This exercises the second still-size fallback. Check lighting,
orientation, focus and a photo saved by the app on the device.

前摄超时后切回后摄，80 MHz 下出现 RDI0 溢出。将 VFE 最低频率设为 200 MHz
后，切换前后分别收到 4 帧与 12 帧，未再出现溢出。默认 EGL 去马赛克失败，
停流时有请求未完成，libcamera 触发断言。CPU 路径收到 6 帧 1280×960 预览与
3 帧 1904×1072 拍照候选尺寸。应用保存、方向、对焦及实际光照下的画质另验。

#### Front clock and crop · 前摄时钟及裁切

The 029D1F SOFTWARE hive sets `OEM\Nokia\Camera\FFC\CameraCSI\MaxCsiLanes`
to one. In both 0A214000 and 0A214001 DCC files, mode FF00 starts at (4,4)
and outputs 2592×1944 with PLL multiplier 208 and OP system divider 2.
On this phone, loading only the manufacturer's initialization table left
the receiver idle. With that table removed, multipliers 208 and 200 at
divider 2 delivered frames. Restoring 100 at divider 1 lost the stream and
208 at divider 2 recovered it. Patch 0020 constrains the PLL solver. It
chooses 200 at divider 2 for the 480 MHz link. No OEM table is distributed.
The smaller 2560×1920 test crop had alternating dark frames. Use the default
active area and account for the dummy columns as described below. Recheck exposure and colour under different lighting.

原厂注册表确认前摄单通道。两份模组配置的 FF00 模式均从 (4,4) 开始，
输出 2592×1944，倍频 208，输出二分频。单独加载原厂初始化表仍然超时。
移除该表后，208 和 200 配合二分频都能出帧，切回 100 和一分频再次超时，
恢复 208 和二分频后重新出帧。0020 仅约束该模组的时钟求解器，实测
480 MHz 链路使用 200 和二分频。无需分发原厂配置。2560×1920 测试裁切
曾隔帧变暗，使用默认有效区域。仍需在不同光照下观察曝光与颜色。

#### Reboot and switching · 重启与切换

On one RM-1096 with SD build #2 and the test kernel, both sensors bound
after reboot. Neither optional CCS firmware blob was installed. With the
Camera app closed, run from the device directory as the desktop user.

在一台 RM-1096 的构建 #2 上使用测试内核，重启后两路自动绑定，未安装可选
CCS 固件。关闭相机应用，桌面用户在机型目录运行以下命令。

```sh
for mode in preview jpeg; do
    for lens in front rear; do
        sh tests/camera-preview.sh "$lens" "$mode" || exit 1
        sleep 1
    done
done
```

| Check · 项目 | Front · 前摄 | Rear · 后摄 |
| --- | --- | --- |
| Black RGB samples during warmup · 预热期全黑采样 | 1/8 | 4/8 |
| 1280×960 RGBA after warmup · 预热后 | 6/6 | 6/6 |
| JPEG markers · 编码头尾 | 3/3 at 2576×1936 | 3/3 at 1904×1072 |

The IMX214 colour bar control returned the same CRC32 (`89cc516d`) on four
frames and was reset to zero. The rear scene was very dark. One preview
interval exceeded one second. Before the reboot, one front JPEG process
ended with an illegal instruction. A retry and the post-boot test passed.
Do not infer image quality, stable frame rate, autofocus or gallery saves
from these checks. The probe uses GStreamer jpegenc, while the app
encodes with Rust. Recheck in daylight with flash off and both lenses clear.

后摄内置彩条四帧校验值一致，测试后已关闭。后摄实景很暗，曾有一次预览间隔
超过一秒。重启前一次前摄 JPEG 测试进程收到非法指令，单独重试及重启后均
通过。脚本通过 GStreamer 编码，应用使用 Rust 编码。仍需在光线充足、镜头无遮挡、
闪光灯关闭时观察取景、方向、曝光、对焦、流畅度以及实际拍照保存。

A second run reversed the lens order with `ORC_CODE=backup` for that
process only. Both previews and both JPEG tests passed. Reopening rear,
front, rear and front with the app's `videoconvertscale` element and the
normal environment yielded 24/24 nonblank preview samples after warmup.
Both mux regulators returned to zero users and both sensors suspended.
No VFE start timeout, RDI overflow or CCI timeout appeared in this boot.

反向顺序复测仅在该组进程设置 `ORC_CODE=backup`，两路预览和 JPEG 均通过。
恢复普通环境，用应用同款 `videoconvertscale` 按后、前、后、前重新打开，
预热后 24 帧采样均非全黑。关闭后两路电源引用归零，传感器均休眠。
本次启动未发现 VFE 首帧超时、RDI 溢出或 CCI 超时。

#### Desktop startup · 桌面相机启动

The Lumia shell runs with `AT_SECURE=1`. libcamera 0.8.0 reads its
environment via `secure_getenv`. Both sensors registered, but the app
logged `No IPA found`, `Creating IPA for software ISP failed` and
`not-negotiated (-4)`. An SSH test with the IPA overrides removed
reproduced the failure. With the installed system YAML, both cameras
delivered six usable preview buffers in the same test. The probe now
clears those overrides automatically. A separate on-device run as the
desktop user asserted `AT_SECURE=1` before opening each lens. Both delivered
six nonblank preview samples after warmup. This probe did not run the UI.
Do not remove shell capabilities.

Lumia 桌面处于安全执行模式。libcamera 会忽略环境变量中的图像处理配置。
修复前，去除 SSH 环境覆盖后复现了应用同样的 IPA 错误。安装系统配置后，
在相同条件下两路均收到六帧有效预览。脚本现在主动清除覆盖项。另用桌面用户
在手机上确认测试进程处于 `AT_SECURE=1`，两路各六帧采样通过。该项独立
验证不操作桌面界面。保留桌面权限。

To check the app itself, close the SSH probe and watch **new** log lines
while opening Camera, switching lenses and returning to the first lens.
Confirm a visible live view for each lens. A saved photo is a separate test.

退出脚本后打开相机，切换镜头再切回，观察实际取景及新增日志。不要把独立
采样通过当作界面验收。确认两路均有画面后，再单独测试拍照保存。

```sh
tail -n 0 -f /var/log/cheip-shell.log | grep -E 'SoftwareIsp|configuring streams|No IPA found|not-negotiated|camera: Internal'
```

Expect `SoftwareIsp` input 2080×1560 RGGB (stride 2600) on the rear and 2600×1944 GRBG
with stride 3256 on the front. No new IPA creation or negotiation error should appear.
后摄和前摄应分别出现上述输入规格，不应再有新的 IPA 创建或协商错误。

#### Front frame alignment · 前摄行对齐

The app opened both cameras and saved photos after the IPA fix. The user
reported a reversed rear view, poor rear image quality and a scrambled
front view. Previous buffer counts and JPEG markers missed this fault.

On 0A2140 the column descriptors `0x5a20` and `0x2008` describe 2592 visible
pixels followed by eight dummy pixels. With the original crop, CAMSS read
3240 bytes per row, but the RAW10 payload occupies 3250 bytes rounded to
3256. Patch 0020 reports the extra columns only on the final transmitter
pad. The sensor crop stays 2592×1944. No OEM file is required.

With Camera closed, run `sh tests/camera-preview.sh front bars` as the
desktop user. This selects the sensor's vertical bars, checks contrast
and vertical alignment in six converted frames, then turns the pattern
off. Four RAW10 captures had CRC32 `11f16781`, with exactly 972 copies
of each of the two Bayer rows. The corrected preview passed and the
2584×1944 JPEG pipeline completed. The phone owner subsequently confirmed that the front view was coherent.
The colour bar test does not assess focus, colour accuracy or orientation.

桌面修复后两路可打开并保存照片。用户反馈后摄方向反、画质差，前摄花屏。
原测试只数帧、查 JPEG 标记，漏掉了行错位。前摄每行 2592 个有效像素后还有
8 个填充像素。RAW10 传输占 3250 字节，按 8 字节对齐后为 3256 字节。
0020 只修正发送端报告的宽度，保留原裁切。无需原厂二进制。

关闭相机后运行上述命令，检查六帧彩条的横向对比度与纵向对齐。实机原始帧
奇偶行各 972 行完全一致，转换后的彩条及 2584×1944 内存 JPEG 测试通过。
机主后来确认前摄不再花屏，方向与画质复测见下文。

#### Orientation, framing and exposure · 方向、取景与曝光

Both views were upside down and soft after correcting the stride. The RM-1096 shell now
defaults `CHEIP_CAMERA_TURN` to 180. The owner confirmed upright orientation with that value.
The app logged a saved photo at the new rear capture setting. Device tree angles stay at rear 90° and front 270°, yielding 270°
and 90° clockwise in portrait. Check a fresh photo of upright text in
the gallery as well as the viewfinder. Only the front preview is mirrored.

前摄行对齐已由机主确认。两路画面原来均倒置，桌面额外旋转 180° 后，机主确认方向正常。
竖屏下后摄顺时针转 270°，前摄转 90°。用正立文字检查预览
和相册里的新照片，前摄只在预览中镜像。切换横竖屏再复测一次。

The earlier 1920×1080 measurements are historical. The IMX214 now bins
a 4160×3120 window to 2080×1560 in the sensor. This avoids the old
central crop and keeps four CSI lanes. See the [IMX214 binning
reference](https://github.com/rockchip-linux/kernel/blob/develop-4.4/drivers/media/i2c/imx214.c).
The software ISP negotiated 2048×1536 before preview scaling. The test
script received 2072×1560 rear and 2584×1944 front JPEGs in memory.
Both sensor bar patterns passed. libcamera resets IMX214 test mode at
startup, so the script arms it after receiving the first frame.

后摄旧版 1920×1080 数据仅作对照。现从 4160×3120 窗口做 2×2 合并，
输出 2080×1560，预览缩放前协商到 2048×1536。测试脚本在内存中验证了
后摄 2072×1560、前摄 2584×1944 的 JPEG。两路彩条均通过。脚本在首帧后
才打开测试图案，避免 libcamera 初始化时将后摄测试图案关闭。

Close Camera, keep both lenses uncovered in steady light and run each
command separately from the device directory as the desktop user.
The exposure run prints sampled green means and control values, with no
image data. It also reports preview throughput, p95, the longest gap and
gaps above 250 ms. This measures appsink delivery before UI rendering.
Compare only the same scene, distance and lighting.

关闭相机，固定手机与光源，保持镜头无遮挡。在设备目录以桌面用户逐项运行。
曝光测试输出绿色通道抽样均值、控件读数、帧率、P95、最长间隔和超过 250 毫秒
的次数。测的是应用接收帧的节奏，不包含桌面渲染耗时。不保存图片，仅在同一场景下比较。

```sh
for lens in rear front; do
    for mode in bars preview jpeg exposure; do
        sh tests/camera-preview.sh "$lens" "$mode" || exit 1
        sleep 2
    done
done
```

Front 0A2140 previously started as low as one line of exposure. After
probe it now starts at the mode default of 1957 lines. The fallback
controller requested steps of one but the sensor needs multiples of 16.
An index of 8 now maps to code 128 (2×). In one fixed scene the unrestricted
loop oscillated between 4× and 5.33×, with sampled green means of 156
and 177. The 2× ceiling held near 120 from frame 32 through 112.
This trades very low light brightness for stability. Recheck in daylight,
artificial light and dim light. A buffer or JPEG pass cannot establish
optical sharpness, colour accuracy or an acceptable frame rate.

前摄初次启动的曝光曾低至 1 行。现在按当前模式默认值 1957 行初始化，
把软件每步 1 映射为硬件每步 16。增益索引 8 对应寄存器值 128，即 2 倍。
固定场景下，全范围测试在 4 倍与 5.33 倍间振荡，抽样绿色均值 156 和 177
交替。限制为 2 倍后，第 32 至 112 帧的定期采样稳定在约 120。极暗环境
提亮能力会受限。需要分别检查日光、室内灯光和暗处表现。编码通过不能
证明光学清晰度、色彩或流畅度合格。

#### Rear focus · 后摄对焦

The 11AD17 settings in all four RM-1096 DCC variants specify AF address
0x1c (7-bit 0x0e) and focus register 0x03. The test unit returned 0x6405
at 0x00..01. This identifies the tested revision, not a vendor part number.
Patch 0018 checks the board, module, manufacturer and controller before
creating a V4L2 absolute focus control. The tested range is 0–472. The
driver ramps by at most eight codes per step, reads the final code back
and parks at zero before the sensor loses power. It does not implement
continuous autofocus or tap to focus.

A stationary target gave peak short-range edge response around 352–360.
In a second pass through the V4L2 control, the measured response at 352,
0 and 352 was 52.63, 13.57 and 51.24. This is a relative detail metric on
one scene. Compare the same target at the same distance. It is not an
optical resolution measurement. Check for lens errors after closing Camera.

四份原厂 11AD17 配置都指向七位地址 0x0e、位置寄存器 0x03。
实机读到的 0x6405 用于限定控制器版本，不能据此确定零件型号。补丁 0018
核对机型、模组、厂商和控制器后提供 V4L2 绝对焦点，范围 0–472，每步不超过
8，读回最终值，断电前回到零位。当前采用实测固定初始焦点，不支持连续或
点击自动对焦。同一场景用控件按 352、0、352 复测，短距离边缘响应分别为
52.63、13.57、51.24。此值只适合同机位相对比较，不能换算成光学分辨率。

```sh
dmesg | grep -Ei '11AD17|lens move failed|could not park|RDI.*overflow'
cat /sys/bus/i2c/devices/[56]-0010/power/runtime_status
```

#### Preview cadence · 预览间隔

After orientation and focus correction the owner still saw choppy video.
With the stock two CPU workers a 36-frame rear run averaged 3.78 fps
with a 1.35 s gap. Neither extra workers nor longer sensor blanking
reliably removed the stalls. GPU debayer returned no usable samples.
The device retains the CPU ISP, default thread count and original frame
timing. Patch 0020 cycles four RDI drop periods for short masks on
MSM8226 to avoid repeating the last period when two updates arrive in
one frame. Preview and still resolutions are unchanged.

方向修正后机主仍反馈预览卡顿。原来的两线程配置下，后摄一次 36 帧测试
只有 3.78 帧/秒，最长间隔 1.35 秒。增加线程、延长帧间消隐都没能稳定
消除停顿。GPU 测试没能输出有效帧。保留 CPU 处理、默认线程数和原始
时序，在补丁 0020 中仅对 MSM8226 的短掩码 RDI 路径轮换四个丢帧周期，
避免一帧内更新两次时周期值回到原值。预览和拍照分辨率都未下调。

| 120 frames after warmup · 预热后 120 帧 | fps | p95 | Max · 最长 | >250 ms |
| --- | ---: | ---: | ---: | ---: |
| Rear · 后摄 | 9.51 | 132 ms | 159 ms | 0 |
| Front · 前摄 | 8.52 | 126 ms | 147 ms | 0 |

Repeat on a fresh camera test boot and after switching lenses. Compare
with the app while panning slowly, including portrait and landscape.
The table excludes desktop rotation, rendering and shutter latency.

在相机测试内核冷启动以及镜头切换后分别复测。横竖屏缓慢平移手机，对照
应用体验。上表不含桌面旋转、渲染和快门延迟。

<a id="atlas-armv7"></a>
## ARMv7 renderer regression · 渲染回归

After the [local desktop build](BUILD.md), use the same `w` directory and the Rust target `armv7-unknown-linux-musleabihf`. Install `qemu-user` for `qemu-arm`. Run from the repository root.

按[本地构建](BUILD.md)编译桌面后，保留原来的 `w` 变量和 ARMv7 Rust 工具链，安装 `qemu-user`，在仓库根目录执行。

```bash
python3 devices/microsoft-makepeace/tests/atlas-armv7.py "$w/prepared/source/shell/vendor/femtovg-0.28.0"
```

Expect five passes for 1, 511, 1024, 2047 and 2048 rows. The test runs the exported copy loop on a simulated 32-bit Cortex-A7. Check on-device rendering separately in test 3.

预期 5 组全部通过。原版代码在 2048 行时分配长度溢出。此项只覆盖 32 位图集扩宽逻辑，显示效果和流畅度仍按测试 3 验收。
