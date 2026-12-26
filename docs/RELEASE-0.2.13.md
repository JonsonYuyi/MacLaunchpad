# MacLaunchpad 0.2.13

### 简体中文

本版放大了安装图标的九宫格，去掉内层底板，避免在 macOS 27 上出现双层边框。适用于 Apple 芯片 Mac，最低部署目标 macOS 15。支持简体中文与英文。支持 Dock 启动、双指翻页、跨文件夹拖放、搜索、布局备份与可选四指手势。本版默认跟随系统语言。右键空白处选「语言 → English」即可切换，选「Language → 简体中文」可切回。已有布局和文件夹名称保持原样。

1. 下载 `MacLaunchpad-0.2.13-arm64.dmg` 和 `SHA256SUMS.txt`。在下载目录运行 `shasum -a 256 MacLaunchpad-0.2.13-arm64.dmg`，比对同名文件的校验值。
2. **当前仅为本地临时签名（ad hoc），未使用 Developer ID，未经 Apple 公证。** 核对来源后将应用拖入「应用程序」，推出映像并从「应用程序」打开。若仅因无法验证开发者或公证被拦截，且确信来源可信、文件未被改动，可按 [Apple 说明](https://support.apple.com/zh-cn/102445)在「系统设置 → 隐私与安全性」选择「仍要打开」。校验不符、提示损坏或恶意软件时请停止安装。无需关闭安全功能。
3. 首次打开会尝试只读导入旧布局。已有布局备份时，可右键空白处「导入布局…」。无旧数据库或备份时会按已安装应用生成新布局。四指手势默认关闭，使用非公开接口，兼容性可能随系统更新变化。

### English

Larger tiles on a transparent background eliminate the extra frame seen on macOS 27. For Apple silicon Macs targeting macOS 15 and later. Available in English and Simplified Chinese. Open from the Dock, swipe between pages, drag across folders, search, back up a layout or enable four-finger gestures. MacLaunchpad follows your macOS language preference. Right-click empty space and choose **Language → English** to switch. Your layout and existing folder names are preserved.

1. Download `MacLaunchpad-0.2.13-arm64.dmg` and `SHA256SUMS.txt`. In the download folder run `shasum -a 256 MacLaunchpad-0.2.13-arm64.dmg` and compare the matching entry.
2. **Ad hoc signature only. No Developer ID signature or Apple notarization.** Verify the source, drag the app to Applications, eject the image and open the installed copy. If blocked solely because the developer or notarization cannot be verified, and you trust the source and verified the file, follow [Apple’s instructions](https://support.apple.com/en-us/102445) for Privacy & Security → Open Anyway. Stop on a mismatch, damage or malware warning. Keep system protections enabled.
3. First launch attempts a read-only migration. Right-click empty space and choose **Import Layout…** to load a backup. With no legacy database or backup, the app starts with a fresh grid. Optional gestures are off by default and use undocumented interfaces that can change.

**GPL-3.0-only** · 对应源码 / Corresponding source　 `MacLaunchpad-0.2.13-source.zip` is available separately and inside the disk image. See `LICENSE` and `INSTALL.txt` in the image.
