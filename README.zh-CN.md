# MacLaunchpad

[English](README.md) · **简体中文**　 / 　[项目首页](https://jonsonyuyi.github.io/MacLaunchpad/) · [下载 Mac 版（M 系列）](https://github.com/JonsonYuyi/MacLaunchpad/releases) · [安装指南](INSTALL.txt) · [更新记录](CHANGELOG.md)

从 Dock 点开，双指轻扫翻页，凭记忆找到常用的应用。MacLaunchpad 用 Swift 和 AppKit 重现了经典启动台的操作方式，也能在旧系统布局仍可读取时，把你排好的页面和文件夹一起带过来。

**macOS 15 起 · Apple 芯片（M 系列） · 简体中文和英文 · GPL-3.0-only**

暂不支持 Intel Mac。

![示例首页，有两页应用、居中的搜索框和第一行的 Studio 文件夹](docs/images/home.png)

| 打开 Studio 文件夹 | 直接输入 Note 搜索 |
| :--- | :--- |
| [![Studio 文件夹中的 11 个示例应用](docs/images/folder.png)](docs/images/folder.png) | [![搜索得到 Notes、Notebook、Notepad](docs/images/search.png)](docs/images/search.png) |

以上是程序使用示例图标和合成背景绘制的界面。安装后会显示你自己的应用。能读取静态墙纸时，程序会用它生成模糊背景。

## 安装

1. 从 [Releases](https://github.com/JonsonYuyi/MacLaunchpad/releases) 下载文件名以 `-arm64.dmg` 结尾的磁盘映像和 `SHA256SUMS.txt`。按[安装指南](INSTALL.txt)核对校验值。
2. 将 MacLaunchpad 拖入「应用程序」，推出映像，再从「应用程序」打开。把安装好的 App 拖到 Dock 就能固定。
3. 点击空白处或按 Esc 收起。按 ⌘Q 完全退出。重启后从 Dock 打开一次即可重新使用手势。

> **首次打开可能会被 macOS 拦截。** 当前安装包使用本地临时签名（ad hoc），没有 Developer ID 签名，也未经 Apple 公证。仅当拦截源于开发者或公证无法验证，且你确认来源可信、文件未被改动时，才可在尝试打开后按 [Apple 官方说明](https://support.apple.com/zh-cn/102445)前往「系统设置 → 隐私与安全性 → 仍要打开」。若校验不符、报告损坏或恶意软件，请停止安装。无需关闭系统安全功能。也可以[从源码编译](#从源码编译)。

## 切换语言

默认跟随 macOS 的语言偏好。右键空白处选择「语言 → English」，界面立即切换到英文。要切回中文，选择「Language → 简体中文」。选择「跟随系统」可以恢复默认设置。

语言偏好单独保存在本机，切换时不会改动已有应用名、文件夹名和排列。系统文件选择窗口及部分系统错误信息仍由 macOS 决定显示语言。

## 保留你的排列

**还没升级系统**　先打开一次，确认页面和文件夹正确。右键空白处，选择「导出布局…」，把 JSON 文件和 Mac 备份一起妥善保存。它只记录布局，不含应用本体。

**已经升级系统**　已有本地布局时直接沿用。首次启动时会尝试只读导入旧版启动台数据库。若旧数据库不可用，程序会扫描常用应用目录，再由你通过「导入布局…」恢复之前导出的 JSON。没有备份和可读取的旧数据库时，无法推断以前的文件夹和顺序。

**日常使用**　每次打开会在后台扫描应用，按 ⌘R 可手动刷新。也可把访达里的 .app 拖进来。灰色图标代表暂时没找到应用，右键可隐藏。重新安装并刷新后，可从空白处的「恢复隐藏的图标」找回。

## 常用操作

| 想做什么 | 怎么做 |
| :--- | :--- |
| 翻页 | 双指左右轻扫、鼠标滚轮、页码圆点或 ⌘← / ⌘→ |
| 查找并启动 | 直接输入中文或英文，支持显示名和文件名。用方向键选择，回车打开 |
| 排序和归类 | 拖至图标两侧插入，拖到另一个应用中央建立文件夹。点文件夹标题改名 |
| 跨页或跨文件夹 | 拖到边缘停留翻页。拉远离开文件夹后保持按住，悬停在另一个文件夹上即可进入 |
| 撤销排列 | ⌘Z 撤销本次运行内最多 40 步布局操作。拖动中按 Esc 取消 |
| 在访达定位 | 按住 ⌘ 点按图标，或用右键菜单 |

只想收起图标时，请用右键菜单的「隐藏图标」。整理模式下，点 × 可能会提示将符合条件的应用移到废纸篓。**布局撤销不能恢复被移到废纸篓的应用。**

## 四指手势（可选）

四指手势默认关闭。在「系统设置 → 触控板 → 更多手势」中关闭系统的「App」或旧版「启动台」手势，然后在 MacLaunchpad 空白处右键，选择「四指手势」。MacLaunchpad 不会更改系统设置。

**外接触控板（内测版）** 默认不勾选。使用 Magic Trackpad 时，先勾选这项。如果手势原本关闭，确认后会启用「捏合打开，保留显示桌面」。几秒后重新打开菜单，看到「正在监听外接触控板」即可尝试捏合与张开。若一直显示「等待外接触控板连接…」，请检查设备连接。取消勾选即可停止试用。

- **捏合打开，保留显示桌面**　适合保留系统「显示桌面」的人。用拇指和另外三指捏合打开 MacLaunchpad，张开四指收起。在其他应用中，张开手势仍由系统处理。
- **捏合打开，张开收起**　适合已经手动关闭系统「显示桌面」的人。两种动作均由 MacLaunchpad 处理。

第一种模式会短暂比较窗口编号和位置，尝试恢复被系统移走的窗口。多屏或系统更新后可能有延迟，必要时用系统「显示桌面」快捷键还原窗口。手势使用非公开接口 MultitouchSupport 和 CoreDockSendNotification，未来可能失效。此时仍可从 Dock 打开。

## 本机数据

无需账号，没有遥测或联网更新。触点和用于判断桌面状态的窗口位置只在内存中短暂处理。布局保存在 `~/Library/Application Support/MacLaunchpad/`。

- `layout.json` 保存当前排列。`original.json` 是首次布局，可通过「恢复首次布局…」还原。
- `before-import.json` 保留最近一次替换前的布局。
- 导出文件可能包含应用名称、文件夹名和本机路径。请勿把它放入公开仓库或问题报告。

## 从源码编译

在装有 Apple 命令行开发工具的 Apple 芯片 Mac 上，进入解压后的项目目录，运行以下命令。

```sh
./test.sh
./build.sh
```

产物为 `dist/MacLaunchpad.app`。最低部署目标为 macOS 15，未覆盖每个系统版本。未提供 Intel 构建。没有接管系统 App Store 下载进度或系统级卸载流程。开发测试、演示图生成和打包方法见[开发说明](docs/DEVELOPMENT.md)。

## 许可和致谢

本项目按 [GNU GPL 第 3 版](LICENSE)（`GPL-3.0-only`）发布。项目提供免费下载。许可允许收费分发，分发者须遵守适用的源码提供、版权声明和许可等要求。详见 [NOTICE](NOTICE.txt)。

项目独立开发，与 Apple 无隶属关系。触控接口参考 [Launchpad 的 CMultitouch](https://github.com/zxing258974/Launchpad/tree/main/Sources/CMultitouch)，桌面指令参考 [yabai](https://github.com/asmvik/yabai/blob/master/src/space_manager.c)，交互设计参考 [LaunchNext](https://github.com/RoversX/LaunchNext) 的功能说明。程序图标由 [Swift 脚本](Tools/Icon.swift) 绘制。
