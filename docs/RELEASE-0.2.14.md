# MacLaunchpad 0.2.14

### 简体中文

右键 MacLaunchpad 空白处，选择「四指手势 → 外接触控板（内测版）」即可试用 Magic Trackpad。默认关闭，升级后保留原有手势设置。首次启用时按提示确认，再打开菜单可查看连接状态。外接设备兼容性仍在测试中。适用于 M 系列 Mac，需 macOS 15 或更高版本。

1. 下载 `MacLaunchpad-0.2.14-arm64.dmg` 和 `SHA256SUMS.txt`。在下载目录运行 `shasum -a 256 MacLaunchpad-0.2.14-arm64.dmg`，比对同名文件的校验值。
2. **当前仅为本地临时签名（ad hoc），未使用 Developer ID，未经 Apple 公证。** 核对来源后将应用拖入「应用程序」，推出映像并从「应用程序」打开。若仅因无法验证开发者或公证被拦截，且确信来源可信、文件未被改动，可按 [Apple 说明](https://support.apple.com/zh-cn/102445)在「系统设置 → 隐私与安全性」选择「仍要打开」。校验不符、提示损坏或恶意软件时请停止安装。无需关闭安全功能。
3. 首次打开会尝试只读导入旧布局。已有布局备份时，可右键空白处「导入布局…」。无旧数据库或备份时会按已安装应用生成新布局。四指手势默认关闭，使用非公开接口，兼容性可能随系统更新变化。

### English

Right-click empty space in MacLaunchpad and choose **Four-Finger Gestures → External Trackpad (Beta)** to try a Magic Trackpad. The option is off by default. Existing gesture settings are preserved. Confirm if prompted and reopen the menu to check the connection. External hardware compatibility is still being tested. Requires an M-series Mac running macOS 15 or later.

1. Download `MacLaunchpad-0.2.14-arm64.dmg` and `SHA256SUMS.txt`. In the download folder run `shasum -a 256 MacLaunchpad-0.2.14-arm64.dmg` and compare the matching entry.
2. **Ad hoc signature only. No Developer ID signature or Apple notarization.** Verify the source, drag the app to Applications, eject the image and open the installed copy. If blocked solely because the developer or notarization cannot be verified, and you trust the source and verified the file, follow [Apple’s instructions](https://support.apple.com/en-us/102445) for Privacy & Security → Open Anyway. Stop on a mismatch, damage or malware warning. Keep system protections enabled.
3. First launch attempts a read-only migration. Right-click empty space and choose **Import Layout…** to load a backup. With no legacy database or backup, the app starts with a fresh grid. Optional gestures are off by default and use undocumented interfaces that can change.

**GPL-3.0-only** · 对应源码 / Corresponding source　 `MacLaunchpad-0.2.14-source.zip` is available separately and inside the disk image. See `LICENSE` and `INSTALL.txt` in the image.
