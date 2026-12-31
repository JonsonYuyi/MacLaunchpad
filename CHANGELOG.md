# MacLaunchpad · 更新记录

## 0.2.15

- Right-click empty space and choose **Update Policy**. By default MacLaunchpad checks daily and asks before downloading. You can turn checks off or install verified updates on quit.
- 右键空白处，在「更新策略」中选择更新方式。默认每天在后台检查，下载前先询问。也可以关闭自动检查，或让应用在退出时安装已验证的更新。

## 0.2.14

- Added **External Trackpad (Beta)** under **Four-Finger Gestures**. It is off by default, works independently of the built-in sensor and retries after disconnection.
- 「四指手势」新增「外接触控板（内测版）」，默认关闭。勾选后可尝试使用一块外接触控板，断开后会自动重试连接。内建触控板的手势设置保持不变。

## 0.2.13

- The installed icon now has nine larger tiles on a transparent canvas. This avoids a second frame on macOS 27. The website retains its original silver background.
- 安装图标只保留九个放大的色块，使用透明背景，避免在 macOS 27 上叠出两层底板。网页图标仍使用原有银灰底座。

## 0.2.12

- A silver backing, smaller tiles and a neutral center bring back the classic Dock icon proportions. The build draws every size in Swift.
- Dock 图标改用银灰底座和更小的九宫格色块，中心为银色。各尺寸均由 Swift 绘制。应用功能和布局格式保持不变。

## 0.2.11

- Added English and Simplified Chinese menus, search, accessibility labels, dialogs and error messages. Right-click empty space to switch languages without restarting or changing your layout.
- 菜单、搜索框、无障碍标签、确认弹窗和错误提示支持中英文。右键空白处即可切换语言，无需重启，保留原有排列。
- The English guide now uses the English menu labels and screenshots. 英文指南改用英文菜单名和界面截图。

## 0.2.10

- Four-finger spread starts fading the icons earlier. On one display, the launcher can request window restoration while Show Desktop is still moving windows outward.
- 四指张开时，图标与搜索框更早开始淡出。单屏下确认窗口正被「显示桌面」移走后，可提前请求还原窗口。
- The distribution build has its own app identifier, layout directory and Swift-drawn icon. The disk image includes the matching source and installation notes.
- 分发版采用独立应用标识、布局目录和自行绘制的图标。磁盘映像内附对应源码与安装说明。

## 0.2.8 – 0.2.9

- Added optional four-finger gestures and a mode that keeps the system Show Desktop gesture available outside the launcher.
- 增加可选的四指手势，支持在启动台外继续使用系统的「显示桌面」。

## 0.2.6 – 0.2.7

- Dismiss when switching apps through the Dock or ⌘Tab. Keep internal drags inside the launcher until the user intentionally drags a file out.
- 从 Dock 或通过 ⌘Tab 切换应用时自动收起。拿起图标和跨文件夹拖动时保持启动台可见。

## 0.2.4 – 0.2.5

- Widened the page-turn area inside folders, added a pause between turns and removed unnecessary empty pages. A single drag can cross folder boundaries.
- 扩大文件夹边缘的翻页区域，连续翻页时增加停顿。末页未满不再新建空页。可一次拖动跨越多个文件夹。

## 0.2.1 – 0.2.3

- Refined swipe and snap-back transitions, added a dismissal animation and adjusted wallpaper blur.
- 改进翻页与回弹衔接、收起动画和墙纸模糊度。
