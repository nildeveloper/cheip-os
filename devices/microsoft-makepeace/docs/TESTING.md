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

If the phone fails to boot, power off, return to the original card and keep the failed card for readback. Capture the last visible boot stage and the bootloader's last Linux log separately. Empty logs do not prove that the kernel never ran.

若无法启动，关机换回原卡，保留故障卡供回读。记录最后可见阶段及引导器上次 Linux 日志。空日志无法单独证明内核没有运行。
