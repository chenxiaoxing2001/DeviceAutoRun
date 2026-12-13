# 自动运行 · DeviceAutoRun

**[下载 macOS 安装包（DMG）](https://github.com/chenxiaoxing2001/DeviceAutoRun/releases/download/v5/DeviceAutoRun-v5-arm64.dmg)**　·　[ZIP](https://github.com/chenxiaoxing2001/DeviceAutoRun/releases/download/v5/DeviceAutoRun-v5-arm64.zip)　·　[SHA256](https://github.com/chenxiaoxing2001/DeviceAutoRun/releases/download/v5/SHA256SUMS.txt)

连接声卡时打开调音软件，拔掉声卡后自动退出。自动运行常驻 macOS 菜单栏，最多可同时配置 10 条设备与应用的关联规则。

![规则设置窗口](Panel.png)

## 设置第一条规则

1. 接好设备，点击「刷新设备和应用」。可选择 USB、音频设备、显示器、输入设备或网络接口。
2. 选定应用，勾选「接入打开」并启用规则。勾选「打开后隐藏」可让应用在后台运行。
3. 按需开启「断开退出」。程序每两秒检测一次，连续两次未发现设备才请求退出。**手动打开的应用也会收到退出请求**，请及时保存工作。

关闭窗口后监测继续运行。点击菜单栏的闪电图标可重新打开设置或退出。[更多使用说明](使用说明.md)

## 安装与首次打开

发行包适用于 **Apple Silicon（arm64）和 macOS 15 或更高版本**。未提供 Intel 二进制包。

打开 DMG 或解压 ZIP，将「自动运行」拖入「应用程序」，再双击打开。首次使用时规则为空。登录启动为可选配置。

本版仅使用本地临时签名，未经 Apple 公证。若系统阻止打开，请先确认来源和校验值。确认信任后，可在「系统设置 → 隐私与安全性」中选择「仍要打开」。

## 从源码构建

安装 Xcode 命令行工具和 Python 3，在仓库根目录运行以下命令。脚本会生成图标、编译 Swift 源码并为应用临时签名。

```sh
zsh build.sh
open 自动运行.app
```

## 许可

[MIT License](LICENSE) © 2026 chenxiaoxing2001
