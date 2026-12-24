# Lumia 640 XL LTE 双卡版（RM-1096）

[English](README.md) · [补丁说明与排查索引](docs/PATCHES.zh-CN.md) · [构建与适配进展](docs/BUILD.md) · [新卡验收](docs/TESTING.md)

维护者 [nildeveloper](https://github.com/nildeveloper) · 移植验证阶段 · MSM8926 · ARMv7 · 1 GB 内存

## 支持范围

本目录仅针对 RM-1096。其他 640 XL 版本需要分别核对主板、触控和无线器件。
此前真机已验证 SD 启动、显示、触摸、GPU、旋转、唤醒、USB 网络、扬声器和蓝牙。
新卡仍待验收。Wi-Fi 首次初始化可能报错 38，蓝牙音频偶有杂音。
NFC 已枚举，读卡待验。相机、手电筒、蜂窝通信和卫星定位尚不可用。

## 构建

[板级构建入口](build.sh) 分别生成内核及设备树。设备树仅接受 0.6.46 原版
Makepeace 输入，已修正 BMA250E 方向矩阵、无线中断及 MSM8926 基带绑定。
保留启动参数 `cheip.off=modem`。要生成配套的完整镜像，请按[构建指南](docs/BUILD.md)操作。

## 安装和回退

1. 确认手机已有可用的 SD 引导。备份数据，保留旧卡，另备一张 microSD 卡。
2. 解压完整的 RM-1096 镜像产物，核对 `build-info.json` 中的型号及提交号。
   在镜像目录执行 `sha256sum -c SHA256SUMS`，macOS 使用 `shasum -a 256 -c SHA256SUMS`。
3. 用 Etcher 写入备用卡。**所选磁盘会被清空。** 校验后安全弹出，关机插卡，
   退出调试模式并启动。首次设置后修改密码。
4. 按[验收表](docs/TESTING.md)记录新卡表现。回退时关机换回旧卡，无需改动内部存储。
