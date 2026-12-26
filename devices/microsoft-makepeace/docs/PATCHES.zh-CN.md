# RM-1096 补丁说明与排查索引

[English](PATCHES.md) · [构建指南](BUILD.md) · [真机验收表](TESTING.md) · [设备说明](../README.zh-CN.md)

适用于 Lumia 640 XL LTE 双卡版 RM-1096，基于 Cheip OS 0.6.46。**完整的 RM-1096 构建会自动应用 20 个设备内核补丁和 5 个用户空间补丁。** 另有 13 个上游公共内核补丁。下文的编号只指设备内核补丁。

## 先按现象查

| 现象 | 优先查看 | 当前证据与下一步 |
| --- | --- | --- |
| 开机慢，Wi-Fi 首次启动报 38 | [无线与启动](#无线与启动) | 旧卡能恢复联网，首次失败仍能复现。分开记录桌面可操作和 Wi-Fi 关联时间。 |
| 蓝牙卡顿、锁屏暂停、连上仍外放 | [音频与锁屏](#音频与锁屏) | 旧卡有流畅播放记录，也有杂音。分别检查出声端、锁屏音、断开重连。 |
| 屏幕不灭、旋转异常、下拉卡顿 | [显示与传感器](#显示与传感器) | 旧卡熄屏、唤醒、旋转和三个顶部按钮曾通过。新卡复测闪烁及亮度条重叠。 |
| 浏览器退回桌面、中文显示不全 | [浏览器与中文](#浏览器与中文) | 旧卡曾确认 WebKit 库损坏。中文已通过主机测试，排版和输入待真机验收。 |
| 有相机或手电补丁，功能仍不可用 | [相机与手电筒](#相机与手电筒) | CAMSS 仍关闭，闪光灯只提供读数。不要强制开流或点灯。 |
| 没有蜂窝、GPS 或 NFC 读卡结果 | [基带、定位与 NFC](#基带定位与-nfc) | 基带保持离线。网络定位、卫星定位、NFC 读卡分别验收。 |

**怎么看验证结果**　“旧卡”指历次真机测试，不能代替新镜像验收。“主机检查”涵盖能在构建机复现的逻辑。“只读诊断”只增加可观测信息。表中每行最后一列说明验收条件，尚未取得的结果不算通过。

## 哪个镜像包含这些补丁

[公共发布流程](../../../.github/workflows/release.yml)生成的 `dist-qcom-msm8226.img.xz` 是基础镜像。只切换到 Makepeace 设备树不会应用这 25 个补丁。设备 PR 保留公共内核。在 `dev/microsoft-makepeace` 上，[可选设备内核](../kernel/README.md)应用 20 个补丁，[完整镜像](BUILD.md)还会应用 5 个用户空间补丁。开发分支的[手动工作流](https://github.com/nildeveloper/cheip-os/blob/dev/microsoft-makepeace/.github/workflows/makepeace.yml)使用同一套设备脚本。

刷卡前，核对产物 `makepeace-rm1096-sd-<运行号>` 中的 `build-info.json`。确认 `model` 为 `RM-1096`、`source` 对应预期提交、`kernel` 为 `6.16.12-makepeace`、`modem` 为 `off`，再按[安装说明](../README.zh-CN.md)校验镜像摘要。

## 补丁如何进入镜像

| 顺序 | 入口 | 做了什么 |
| --- | --- | --- |
| 1. 内核 | [build.sh](../build.sh) | 从固定的 [6.16.12-msm8226-u2](https://github.com/msm8226-mainline/linux/commit/57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8) 导出源码。先应用[上游公共补丁](../../../kernel/)，再按文件名应用 [0001 至 0020](../kernel/)。合并 [config-additions](../kernel/config-additions)，生成内核与配套模块。 |
| 2. 用户空间 | [prepare.sh](../build/prepare.sh) | 在独立的上游源码副本中依次应用 [shell.patch](../patches/shell.patch)、[services.patch](../patches/services.patch)、[browser.patch](../patches/browser.patch)。[中文准备脚本](../pkg/zh-CN/prepare.sh) 最后应用 [zh.patch](../patches/zh.patch)，生成词库、安装译文与字体。 |
| 3. 桌面与服务 | [build-shell.sh](../build/build-shell.sh) · [stage.sh](../build/stage.sh) | 校验渲染库源码并应用 [femtovg.patch](../patches/femtovg.patch)，再交叉编译 ARMv7 桌面，放入服务、私有相机依赖、内存优先级配置和模块。单独替换内核无法获得这些改动。 |
| 4. 设备树与镜像 | [board.py](../kernel/board.py) · [assemble.py](../build/assemble.py) | 在指定版本的原始 Makepeace DTB 上应用 [makepeace.dtsi](../kernel/makepeace.dtsi)。校验全部属性，更新根目录和 `/xl/` 两个副本，让 extlinux 选用后者。重建 initramfs，回读文件并检查两个文件系统。 |

上游和设备补丁都有 `0001` 等编号，排查时带上目录名。上游公共层提供多核启动、GPU、WCN36xx、音频等基础支持。下面只记录 RM-1096 的增量。

### 在大补丁里定位源码

补丁以构建时导出的上游代码为基准。要查看应用后的实现，运行 [prepare.sh](../build/prepare.sh) 后打开输出目录下的 `source/`。也可直接在补丁中搜索下列文件名或标识符。

| 入口 | 在补丁中搜索 |
| --- | --- |
| [shell.patch](../patches/shell.patch) | 启动计时看 `main.rs` 的 `boot_marker`，通知栏看 `screens.slint`，旋转看 `ctl_rotate.rs`，音频看 `player.rs` 和 `system.rs`。相机与手电看 `ctl_camera.rs`、`torch.rs`，定位看 `modem.rs` 和 `wifi_fix.rs`。 |
| [services.patch](../patches/services.patch) | 无线启动看 `wifi_nv_install`、`wifi_epoch` 和 `wifi_retry`，基带检查从 `modem_files_ready` 开始，辅助命令看 `system/cheip-helper`。 |
| [browser.patch](../patches/browser.patch) | 在 `system/cheip-web/cheip-web` 中查 `check_webkit`、`compile_rules`、`on_web_process_terminated`。 |
| [zh.patch](../patches/zh.patch) | 语言表看 `shell/build.rs`，键盘看 `keyboard.slint`。另见[输入法实现](../pkg/zh-CN/pinyin.rs)和[词库生成器](../pkg/zh-CN/dictionary.py)。 |
| [femtovg.patch](../patches/femtovg.patch) | 运行 [build-shell.sh](../build/build-shell.sh) 后，查看 `source/shell/vendor/femtovg-0.28.0` 下的 `src/clip/fill.rs`。 |

## 无线与启动

- **设备树**将 WLAN 中断 145、146 配为高电平触发。[checks.py](../build/checks.py) 会验证旧的边沿触发配置被拒绝。
- **[services.patch](../patches/services.patch)** 修改 `cheip-firmware` 和 `cheip-helper`。按摘要识别 WCN3620 NV，保留未知本地数据。等待无线子系统自动启动，同一轮启动中重复发生 HAL 38 才缩短等待。重试前确认目标、无线活动和停止状态，避免打断蓝牙。无线重启后，确认本轮 HAL 启动成功、无线处理器正在运行且 wlan0 存在时，跳过重复的 6 秒探测等待。确认 HAL 就绪后才让联网和音频启动并行，证据不足时保留原等待。音频 DSP 启动后的 12 秒保护期不变。
- **证据**　原版 0.6.42 启动文件也复现过 38。旧卡一次热重启对照中，关联耗时从 52.38 秒降到 35.86 秒。这个样本不能说明冷启动已修复，也没有证明重新关联导致蓝牙杂音。当前补丁序列未启用 PTA 实验。
- **验收**　按[测试 1、2](TESTING.md)记录同一轮启动的时间和 `hal38`、`wlan-success`、`associations`。先报错后联网，应记为“恢复成功，首次失败仍在”。看不到内核日志时记为未知。

## 音频与锁屏

| 补丁 | 生效条件和作用 | 怎么验 |
| --- | --- | --- |
| [0001 · WCD9306](../kernel/0001-audio-wcd9306.patch) | 将 SLIM TX3/TX4 录音通路限定到有 DEC3/4 的 WCD9306，避免 WCD9302 注册无输入的混音器。 | 分开测麦克风录音和扬声器回放。A2DP 播放不能验证录音链路。 |
| [shell.patch](../patches/shell.patch) | 连接、断开后重新确认输出端，清除 ALSA 配置缓存并重开播放器。蓝牙正在播放时抑制锁屏和解锁音。200/320 ms 缓冲对照需要实验开关。 | 按[测试 4](TESTING.md)用同一首本地音乐对比静置、滑动、锁屏音开关和重连。记录耳机或外放、暂停、重播以及杂音发生时间。 |
| [services.patch](../patches/services.patch) | 给短时蓝牙查询加超时，保留独立的配对与扫描流程。 | 分别确认已配对、连接成功和音乐实际切到耳机。 |

## 显示与传感器

| 补丁 | 生效条件和作用 | 怎么验 |
| --- | --- | --- |
| [0006 · WLED](../kernel/0006-wled-settings.patch) | 只读诊断。读取 PM8226 背光控制器类型、灯串、限流和调制配置，保留引导时的设置。 | 驱动绑定后查看 `module_enabled`、`enabled_strings`。这些字段本身不能控制亮度。 |
| [0016 · 背光开关](../kernel/0016-wled-pm8226.patch) | 在 0006 基础上，为启动时已点亮的 Makepeace 面板注册 `pm8226-wled-power`。桌面通过 `bl_power` 控制开关，亮度滑杆另走原有路径。 | 暗处锁屏，检查背光是否完全熄灭，再唤醒。亮度调节单独记录。 |
| [0007 · 电流](../kernel/0007-iadc-current.patch) | 保留 ADC 校准差值的正负号及微安精度。桌面另按 3000 mAh 标称容量处理电量估算。 | 对比插拔 USB 前后的电流方向与量级。电量百分比准确性仍需独立验证。 |
| [0008 · Kionix](../kernel/0008-kxcjk-read-error.patch) | 只在 KXCJK 身份读取失败时增加错误码。RM-1096 上实际工作的加速度计是 BMA250E。 | 旋转异常先查设备树、`bma=registered` 和方向矩阵，不用此补丁判断 BMA 是否正常。 |
| [0010 · Adreno](../kernel/0010-adreno-a3xx.patch) | 添加 `msm_gpu_a3xx_sample` 跟踪点。启用跟踪时记录忙周期、时钟和选择器，保持计数器配置。 | 对比静置与下拉时的样本及闪烁时间。跟踪点本身不提高帧率。 |
| [FemtoVG](../patches/femtovg.patch) | 裁剪图集扩宽前先算行数。原算法用旧字节数乘新宽度，即使结果只需 4 MiB，中间值也会在 32 位平台溢出。 | [ARMv7 回归测试](TESTING.md#atlas-armv7)检查原像素和补零区域。真机另测通知栏和旋转。 |

[设备树](../kernel/makepeace.dtsi) 将加速度计从旧的 0x1e 节点改为 0x18 的 BMA250E。[shell.patch](../patches/shell.patch) 读取 IIO 方向矩阵、适配 APDS9930 光照通道，并将通知栏手势目标与动画进度分离。按[测试 3](TESTING.md)分别检查四向旋转、自动亮度、两级下拉、编辑、电源、设置及横线位置。

## 相机与手电筒

普通镜像关闭 CAMSS。[双摄测试](TESTING.md#camera-modules--双摄模组)仅使用可选设备树，前后摄均已取得原始帧。[stage.sh](../build/stage.sh) 将 [libcamera.yaml](../pkg/runtime/libcamera.yaml) 安装至 `/etc/libcamera/configuration.yaml`，指定 CPU 处理和私有 IPA 路径。Lumia 桌面在安全执行模式下无法依赖 libcamera 环境变量。缺少此文件时，SSH 预览正常，桌面前后摄都提示 `Camera stopped`。[camera-preview.sh](../tests/camera-preview.sh) 已收到 6 帧 RGBA。实机应用已能打开并保存照片。前摄新增 `front bars` 行对齐检查，后摄方向和画质待修正。

| 补丁 | 解决的问题 | 验证条件 |
| --- | --- | --- |
| [0002 · DMA](../kernel/0002-camss-dma.patch) | VFE 每个图像平面只接受一个起始地址，改用连续 DMA 缓冲区。 | 确认使用 `vb2_dma_contig`，后续测试各平面的连续映射。 |
| [0003 · VFE](../kernel/0003-camss-vfe41.patch) | 根据行跨度和高度设置 RDI 帧写入范围，释放时清除配置。 | 后续切换分辨率，核对写入边界和缓冲区完整性。 |
| [0004 · ARM32](../kernel/0004-camss-arm32.patch) | 在 0002 提供连续 DMA 后允许 32 位 ARM 构建 CAMSS。 | 检查 `CONFIG_VIDEO_QCOM_CAMSS=m` 和配套模块。 |
| [0005 · 平台资源](../kernel/0005-camss-msm8226.patch) | 加入 MSM8226 资源和版本判断，部分沿用 MSM8916。寄存器兼容性尚未完整验证。 | 实机 CSID0/1 经 ISPIF 和 VFE 采集测试图通过，外部 MIPI 输入需单独验证。 |
| [0011 · CCS 尺寸](../kernel/0011-ccs-sizes.patch) | 像素阵列只枚举当前格式的真实尺寸，拒绝无效索引。 | 后续比对枚举结果和 `G_FMT`。 |
| [0014 · 采集通路](../kernel/0014-camss-stream.patch) | 处理两个 CSID 共用一个 VFE 的电源引用，补齐失败回退，容许未实现的可选操作。 | 两路逐次启停后可再采集。异常回退与同时采集需单独验证。 |
| [0015 · CCS 状态](../kernel/0015-ccs-core.patch) | 为像素阵列和合并器初始化状态，保留接收端格式，允许原生阵列宽于最终输出。 | 后续验证像素阵列、合并器、缩放器的格式协商。 |
| [0017 · 相机主时钟](../kernel/0017-msm8226-camera-mclk.patch) | 增加 XO 二分频。 | 两路时钟均读回 9.6 MHz，关闭后使用计数归零。 |
| [0018 · 后摄](../kernel/0018-imx214-xclk.patch) | 在 9.6 MHz 输入下保持四通道，使用 2×2 Bayer 合并。 | 2080×1560 后摄输入，彩条通过，内存 JPEG 2072×1560。 11AD17 的 0x6405 控制器已验证绝对焦点 352，未启用自动追焦。 |
| [0019 · 摄像头互斥](../kernel/0019-makepeace-camera-mux.patch) | 对两颗同地址摄像头分别提供逻辑总线，释放供电时同步休眠 CCI。 | 重启后两路均自动绑定。反复切换与失败恢复仍需验证。 |
| [0020 · 前摄输出](../kernel/0020-camera-ccs-output.patch) | 保留原生裁切边界，0A2140 默认取 2592×1944 有效区域，输出时钟至少二分频。 | 计入 8 个填充像素，行距 3256 字节，原始帧和预览彩条对齐，无需原厂二进制。 首次曝光为 1957 行，调整增益步长并限至 2 倍。轮换四个 RDI 周期，见[预览间隔](TESTING.md#preview-cadence--预览间隔)。 |

**RM-1096 供电与识别依据**

- 原厂 029D1F（`02177.00000.15313.35003`）的 DSDT 与 023BEA、02A020、01E551 逐字节相同。后摄 `CAMS` 和前摄 `CAMF` 的 D0 表都先请求 L19 2.80 V，再请求 S4、L6、LVS1 1.80 V，随后申请 CSI 与 PHY 定时器 200 MHz、MCLK 9.6 MHz。后摄依次配置 GPIO26 和 36，前摄为 GPIO27 和 35。前摄还依赖 CAMS，D0 同时请求 CSI0 和 CSI1。D3 先撤控制信号再关时钟和供电。表中请求值不能代替实测值。
- 两个原厂 `qccam*sensor*SMIApp8626.sys` 的查询表相同，记录为 8 位地址 `0x20` 配寄存器 `0x0003`、`0x42` 配 `0x300a`，均使用两字节寄存器地址。换算为 Linux 地址分别是 `0x10` 和 `0x21`。实机逐路供电后，两颗模组都在 CCI0 的 0x10 应答。后摄为 AD17 / 0214，前摄为 2140 / 03BB。
- [CCS](https://github.com/msm8226-mainline/linux/blob/57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8/drivers/media/i2c/ccs/ccs-core.c) 使用批量供电，且解析端点时就需要 `link-frequencies`。0019 管理共享电源的顺序和互斥。禁止把 200 MHz 定时器频率填成传感器链路频率。
- [CAMSS](https://github.com/msm8226-mainline/linux/blob/57a693c8bfc6ba8dd9f737b10b8fff2c6d3484c8/drivers/media/platform/qcom/camss/camss.c) 要求每个可用端点都连接远端。两路占位端点均显式禁用，已在独立测试设备树中验证两路 CSID 测试图。接入传感器时只启用配好双向连接的一路，正常构建仍禁止开启 CAMSS。

**手电筒目前只具备诊断能力。** 下列字段仅在硬件匹配并绑定后才可能出现。不要依据寄存器值猜测安全电流或手动开启升压。

| 补丁 | 只读信息 | 读数的边界 |
| --- | --- | --- |
| [0009 · 闪光灯识别](../kernel/0009-pm8226-flash-id.patch) | `peripheral_type`、`peripheral_subtype` | 识别 PM8226 外设，不注册可点灯的 LED。 |
| [0012 · 控制字段](../kernel/0012-flash-controls.patch) | 0009 识别为 0x18/0x02 后提供 `flash_controls` | 定时和限流字段可能是复位默认值，不能证明安全上限。 |
| [0013 · SMBB 供电](../kernel/0013-pm8226-supply.patch) | 匹配的充电器提供 `flash_supply` | 电压选择值和 USB、温度、升压状态是快照，未实现升压控制。 |

[shell.patch](../patches/shell.patch) 处理相机枚举、预览格式和闪光灯占用关系。它只使用系统已提供的 `white:torch` 节点。[运行依赖](../pkg/runtime/) 中的 libcamera 也无法代替传感器驱动。按[测试 6](TESTING.md)记录界面反馈，分别记录是否实际出帧、是否有可用的灯光驱动。

## 基带、定位与 NFC

- **蜂窝**　设备树使用 `qcom,msm8926-mss-pil` 并移除 `qcom,ext-bhs-reg`。驱动可绑定，镜像用 `cheip.off=modem` 保持 MSS 离线。[services.patch](../patches/services.patch) 加入固件、共享内存、分区别名及备份检查。按测试 2 核对 `ext-bhs=absent` 和 `mss-state=offline`。不要为了验收启用基带。通话、短信和移动数据仍不可用。
- **定位**　[shell.patch](../patches/shell.patch) 区分 GNSS 与一次性网络定位，拒绝过期定位数据。卫星定位仍待基带支持。若用户明确选择网络定位，且定位开关和应用联网权限允许，会向 BeaconDB 发送附近 2 至 16 个有效接入点的 BSSID 和信号强度。不会用 IP 回退，精度半径超过 800 米的结果会被拒绝。网络定位成功不能算 GPS 通过。
- **NFC**　设备树描述 PN547，旧卡已枚举 `nfc0`。先看 `nfc=registered`，再用普通非支付标签验证实际读取。

## 浏览器与中文

| 补丁 | 生效条件和作用 | 怎么验 |
| --- | --- | --- |
| [browser.patch](../patches/browser.patch) | 0.6.46 与旧卡的 WebKit 库同名但内容不同。后台校验 SHA-256，匹配这两个已核实版本之一才编译 Lite 网络过滤规则。校验未通过时保留 CSS 降级路径，网页进程异常时提供重试。旧卡的损坏库曾另行替换，此补丁不会修复损坏文件。 | 按测试 5 依次打开空白页、本地 HTML、公共网页，旋转后返回。区分单页失败、进程退出和整个应用关闭。 |
| [zh.patch](../patches/zh.patch) | 将中文接入语言列表、日期、界面和键盘。依赖 [中文资源](../pkg/zh-CN/) 中的译文、离线拼音和字体。 | 主机已核对译文、字形和词库。按测试 5 切换中英文、选词翻页、删除、重启，检查设置是否保留。 |

## 复测和维护

1. 按[构建指南](BUILD.md)准备源码，运行 [check.sh](../build/check.sh)。其中 [boot-test](../tests/boot-test.sh)、[nv-test](../tests/nv-test.sh)、[backup-test](../tests/backup-test.sh) 分别检查无线重试、NV 保护、分区别名与备份。这些测试使用模拟输入。[browser-test](../tests/browser-test.py) 检查两种已知 WebKit 库摘要、未知摘要和读库失败时的行为。
2. 写入备用卡，按[验收表](TESTING.md)采集 [report.sh](../tests/report.sh) 摘要。记录提交号、镜像校验值、实际现象和时间。报告不包含所有驱动属性，缺失项记为未观察。回退时关机换回原卡。
3. 升级上游时核对补丁所改代码是否已被吸收。特别复查 0002→0004、0006→0016、0009→0012 和 0011→0015。更新 [设备树校验](../kernel/board.py) 前先审查实际属性差异。新增或移除补丁时同步更新中英文索引和验收项。
