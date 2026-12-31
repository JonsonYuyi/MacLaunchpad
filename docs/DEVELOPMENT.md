# Development · 开发与验证

[English README](../README.md) · [中文说明](../README.zh-CN.md)

Use an Apple silicon Mac, a recent Swift compiler and macOS SDK from Apple’s Command Line Tools. Run from the project root. App builds fetch the [Sparkle 2.11.2 archive](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.2) and verify its SHA-256 against `Tools/sparkle.sh`. For offline builds put `Sparkle-2.11.2.tar.xz` in `.build/Dependencies/` or point `MACLAUNCHPAD_DEPS` at the cache directory.

在 Apple 芯片 Mac 上使用较新的 Swift 编译器和 macOS SDK。在项目根目录运行脚本。首次构建会下载 Sparkle 2.11.2 并校验 SHA-256。离线构建可将原始压缩包放在 `.build/Dependencies/`，或用 `MACLAUNCHPAD_DEPS` 指定缓存目录。

| Command | Scope / 作用 |
| :--- | :--- |
| `./test.sh` | Localization, layout, search, page motion and synthetic gesture checks with temporary data. 本地化、布局、搜索、翻页和合成触点测试 |
| `./build.sh` | Compile an arm64 app, draw its icon, include the GPL and apply an ad hoc signature. 编译、绘制图标、附带许可并本地签名 |
| `./Tools/gallery.sh` | Test live language switching and regenerate both home screens, folder and search views with sample data. Requires a logged-in display. 测试语言切换，使用示例数据重新生成中英文首页、文件夹和搜索示例图，需有图形会话 |
| `./Tools/package.sh` | Stage selected files, zip sources, run tests, build, create a read-only DMG with source and write SHA-256 sums. 生成源码包，再测试、编译和制作带源码的只读磁盘映像及校验文件。仅本地操作 |
| `./Tools/test-updates.sh` | Test the three policies, manual checks, signed feed rejection and installation on quit with a disposable app, temporary key and loopback server. Requires Python 3 and a logged-in display. 用隔离应用、临时密钥和本机服务验证三档策略、手动检查、拒绝被改动的更新信息和退出安装。需 Python 3 和图形会话 |
| `./Tools/sign-release.sh` | Maintainers only. Sign the reviewed local release and generate `dist/appcast.xml` without uploading. 维护者核对安装包后在本机签署更新清单，不会上传 |

The release script writes the DMG, ZIP and `SHA256SUMS.txt` into `dist/`. It uses the version in `Info.plist`. Update the version, install instructions, changelog and matching release notes together. Check the PNGs and all included source files for personal data before distributing. Distribute the matching source with the binary. Build timestamps and local signatures may vary.

打包结果在 `dist/`。更改版本时请同步更新 `Info.plist`、安装说明、更新记录与对应版本的发布说明。分发前复查截图和所有源码中的个人信息，二进制与对应源码一起提供。不同机器构建的签名、时间戳和校验值可能不同。

## Signed updates · 更新签名

1. Increase both version fields in `Info.plist` for each release. Sparkle compares `CFBundleVersion`. Run the tests and package the release. Review the DMG, source and checksums before signing. 每次发布递增两个版本号，测试、打包并核对文件后再签名。
2. The signing tool uses the project key in the macOS Keychain under the account `io.github.jonsonyuyi.MacLaunchpad.updates`. Only its public key belongs in `SUPublicEDKey`. Keep the signing key safe and out of the repository, DMG and update site. A Sparkle signature is separate from Apple Developer ID and notarization. 签名私钥保存在钥匙串中，请妥善保管。仓库中只存公钥。更新签名与 Apple 开发者签名和公证相互独立。
3. Publish the exact signed DMG, its source and checksums under the corresponding GitHub release tag (e.g. `v0.2.15`). Verify the download against the local checksum. Then publish the unmodified `dist/appcast.xml` at the root of the Pages site and verify the bytes at `SUFeedURL`. Repackaging requires signing again. 先发布并核验安装包，再将原样的签名清单放到官网根目录。重新打包后须重新签名。

For a fork, change the bundle identifier, feed URL, public key, signing account and release URLs before distribution. See [Sparkle setup](https://sparkle-project.org/documentation/). 分支项目分发前请更换应用标识、更新源、公钥、签名账户和下载地址。

## Optional integration tests · 可选集成测试

- `./test.sh --native` requires an accessible legacy Launchpad database. 需要仍可读取的原版数据库。
- `./test-motion.sh` runs a foreground test app. It reads MacLaunchpad’s initial snapshot, needs at least two pages and uses a temporary store. 前台测试使用首次布局快照，至少需要两页。
- `./test-motion.sh --desktop` actually triggers Show Desktop and moves windows. Save your work first. 此命令会实际触发「显示桌面」，请先保存工作。
- Test physical gestures and a browser-downloaded build on a separate Mac before making compatibility claims. Synthetic input and a local signature check cannot establish either. 合成测试不代表真实触控板体验，本地签名验证也不能代替首次下载测试。

## Code map · 源码导读

| Files under Sources | Responsibility / 职责 |
| :--- | :--- |
| Localization.swift, ../Resources/*.lproj | Language selection and localizable strings / 语言选择与翻译表 |
| main.swift, Board.swift | Window, Dock, keyboard and grid / 窗口、Dock、键盘和网格 |
| Appearance.swift, Preview.swift | Wallpaper, artwork and preview / 墙纸、图标和预览 |
| Catalog.swift, Layout.swift | Read-only migration, app discovery, storage and validation / 只读迁移、扫描、存储与校验 |
| PageMotion.swift, Paging.swift | Swipe tracking and settling / 跟手滑动和回弹 |
| Interaction.swift, Actions.swift | Drag, context menu, undo and JSON / 拖放、菜单、撤销及备份 |
| FourFingerGesture.swift, TrackpadInput.swift, GestureMenu.swift, DesktopReturn.swift | Optional gestures and Show Desktop coordination / 可选手势及窗口还原 |

## Icon artwork · 图标

The app build uses the `dock` variant with a transparent background. The review page uses `standalone` with its own silver plate. Test the installed appearance through macOS because the system may add a frame. The 0.2.13 artwork was checked on macOS 27.3.1. Earlier releases may display the tiles without a frame.

安装包采用透明背景的 `dock` 版本，介绍页采用带银灰底板的 `standalone` 版本。请通过系统图标预览检查实际效果。0.2.13 图标已在 macOS 27.3.1 核对，早期系统可能直接显示九个色块。

```sh
mkdir -p .build/Web.iconset
xcrun swift Tools/Icon.swift .build/Web.iconset standalone
```

The demo uses only generated icons, fictional app names and a synthetic backdrop. Do not use captures of a personal layout for the public gallery. `Tools/Icon.swift` draws the distributed icon. No Apple Launchpad icon file is required.

演示模式使用生成的图标、虚构的应用目录和合成背景。请勿将个人布局预览作为公开演示图。程序图标由 `Tools/Icon.swift` 绘制。
