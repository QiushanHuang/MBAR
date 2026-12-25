<p align="center">
  <img src="docs/images/mbar-icon.png" width="96" alt="MBAR">
</p>

<h1 align="center">MBAR</h1>

<p align="center">
  <strong>One arrow for the menu bar tools you use less often.</strong><br>
  常用图标留在菜单栏，其他应用收进一个下拉栏。
</p>

<p align="center">
  <a href="#english">English</a> · <a href="#中文">简体中文</a> ·
  <a href="https://github.com/QiushanHuang/MBAR/releases/tag/v0.8.1">v0.8.1</a> ·
  macOS 27 · Apple Silicon · <a href="LICENSE">GPL-3.0</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/shelf-29-mono-dark.png">
    <img src="docs/images/shelf-29-mono-light.png" width="552" alt="MBAR icon strip with lock, settings and nine sample tools · 下拉栏图标条">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.1/MBAR-0.8.1-macos-arm64.dmg"><strong>Download DMG · 下载安装包</strong></a>　·　
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.1/MBAR-0.8.1-macos-arm64.zip">ZIP</a>　·　
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.1/SHA256SUMS.txt">SHA-256</a>　·　
  <a href="docs/releases/v0.8.1.md">Release notes · 更新说明</a>
</p>

## English

MBAR is a menu bar manager for Apple Silicon Macs running macOS 27. Keep your VPN in sight, move a display utility to the drop-down shelf, then click its icon to open the same menu you use in macOS. MBAR lives in the menu bar and has no Dock icon.

The interface is in **Simplified Chinese**. The labels below match the app.

**New in 0.8.1** · Match icon colors across the shelf, adjust individual apps, reorder by dragging and fill in missing icons in one pass. [See the changes since 0.7.7](docs/releases/v0.8.1.md#english).

### Install

1. Quit any running copy of MBAR. Download the **DMG** or **ZIP** above. Drag `MBAR.app` into Applications, then open it from there. The build is ad-hoc signed and has no Apple notarization. [Verify the download](#verify) before opening it.
2. Click **打开辅助功能设置** and allow MBAR under Accessibility. Return to MBAR and click **重新检查**. Keep each target app enabled in **System Settings → Menu Bar**.
3. In **菜单栏应用**, find an app with ⌘F and choose where it belongs. New apps start visible. Hiding starts off.

| Choose | Where the app appears |
| --- | --- |
| **常驻菜单栏** | In the macOS menu bar |
| **收入下拉栏** | On the MBAR shelf. Its original icon is hidden when hiding is enabled. |
| **始终隐藏** | Outside the shelf and hidden from the menu bar when hiding is enabled. Use the arrow beside the app in Settings for temporary access. |

Click **打开下拉栏** to try your selection. Use the gear to return to Settings, then turn on **启用隐藏** when ready.

> **Recovery** · Hiding relies on a private macOS interface. If system icons disappear or clicking the clock stops opening Notification Center, right-click the MBAR arrow and choose **显示全部图标**. This pauses hiding and keeps your choices.

### Use the shelf

| Action | How |
| --- | --- |
| Open or dismiss | Click the MBAR arrow. Click outside or press Esc to dismiss an unlocked shelf. |
| Open the original menu | Click an icon. Right-click or Control-click for its secondary action, where supported. The original menu may open at the top of the screen. |
| Navigate by keyboard | Tab or Shift-Tab to move between controls, arrow keys to navigate, Return or Space to open. |
| Keep it open | Click the lock. To close a locked shelf, right-click MBAR and choose **解锁并收起下拉栏**. |
| Open Settings | Click the gear or right-click MBAR → **设置…**. Use ⌘1, ⌘2 and ⌘3 to switch panes. |

### Appearance and layout

| [Layout · 下拉栏](docs/images/shelf-29-layout.png) | [Appearance · 外观](docs/images/shelf-29-compare.png) |
| --- | --- |
| ![Strip, grid and list settings](docs/images/shelf-29-layout.png) | ![Same icons on dark and light backgrounds](docs/images/shelf-29-compare.png) |

**For a consistent row of icons**, right-click MBAR → **下拉栏外观预设 → 统一黑白**. For original artwork with colored indicators, try **静透**. Under **外观 → 图标与文字**, choose one automatic color for the whole shelf or let each item adapt to the area behind it. Use **对照** to preview both backgrounds.

- **外观** offers 12 presets, six materials, solid colors, gradients, adjustable corners and outlines. Set background and icon opacity independently. **存为新预设…** saves a copy.
- **菜单栏应用 → 图标… → 单独设置…** overrides color, size or opacity for one app across presets. Choose **全部跟随 → 应用** to return to global settings.
- **下拉栏** switches between an icon strip, a labeled grid and a list. Choose spacing, size, placement and where the lock and gear sit.
- **下拉栏 → 排序…** lets you follow the system order, sort by name or drag items into a custom order. A shelf snapshot saves the order for later.

**Changing the system menu bar is separate.** Following the system order only reads it. In **排序… → 系统菜单栏**, confirming **应用到系统…** writes eligible third-party positions to macOS preferences. MBAR backs up the previous positions. Use **恢复上次位置…** to restore them. If positions have changed elsewhere, re-read the layout first. Showing all icons leaves the system order in place.

### Choose an icon

Open **图标…** beside an app, or click a missing icon on the shelf. Choose a resource, import a PNG, TIFF or JPEG, or request a native snapshot. The light and dark previews help you spot a logo that disappears on one background.

| Method | What happens |
| --- | --- |
| Local resources or import | MBAR reads installed app assets or a file you select. No Screen Recording access is needed. Choose **更多操作** for automatic matching or one-step undo. |
| One native snapshot | **读取当前原生图标** reads a visible icon. **临时显示并读取** briefly reveals one collected app when needed. Review the result before clicking **使用原生快照**. |
| Fill missing icons | **补全图标…** preselects eligible missing items. Review the selection before starting. Each valid snapshot is saved automatically. Stopping leaves completed items in place. |
| Live refresh | Enable **下拉栏 → 刷新可见的原生图标** to refresh visible icons while the shelf is open. Hidden items can show recognized readings an app exposes through Accessibility. Manually chosen resources and imports take priority. |

A saved snapshot freezes numbers and graphics. Capture it again after the app version changes. Apps with several menu items share a visibility setting and currently lack per-item artwork mapping.

<details>
<summary><strong>Permissions, troubleshooting and upgrades</strong></summary>

- **Accessibility** lets MBAR discover menu items and open menus. **Screen Recording** is optional for native screenshots and live image refresh. MBAR captures no audio, saves only approved icon crops and drops live frames when the shelf closes. Automatic polling never reveals a hidden app to obtain an image.
- **App support** depends on the target app. MBAR has adapters for KeepingYouAwake, MonitorControl, Tailscale, BuhoNTFS Menu, UU Remote, Codex, ScreenPilot, Docker Desktop, UGREEN NAS, Macs Fan Control and Clash Verge Rev. Other apps can use local discovery, imports or snapshots.
- **No apps listed?** Launch the target apps, confirm their menu bar icons are enabled, then press ⌘R in **菜单栏应用**. If upgrading invalidated permission, reauthorize the copy in Applications and restart MBAR.
- **Capture failed?** Check Screen Recording access, wait for the menu bar to settle, then retry. An app may expose no usable image or click action. Use **显示全部图标** to access its native icon.
- **Before upgrading or rolling back**, quit MBAR and back up the `local.qiushan.MBAR` preferences and `~/Library/Application Support/MBAR/`. Older versions may not read new appearance settings. Restore any system ordering changes separately.
- **To uninstall**, show all icons, quit, then remove the app. Saved data stays on disk unless you remove it separately.

</details>

[Build from source](#build) · [Local data](#data) · [Report a problem](https://github.com/QiushanHuang/MBAR/issues)

---

## 中文

MBAR 是一款适用于 **macOS 27 和 Apple Silicon** 的菜单栏管理工具。把常用图标留在系统菜单栏，偶尔才用的工具收进箭头下方。点一下图标，就能打开原应用的菜单。MBAR 常驻菜单栏，不占用程序坞。

**0.8.1 新增** · 整栏统一配色、逐应用外观、拖动排序和批量补全图标。[查看从 0.7.7 升级后的变化](docs/releases/v0.8.1.md#中文)

### 安装

1. 升级前请先退出旧版。下载 [DMG 安装包](https://github.com/QiushanHuang/MBAR/releases/download/v0.8.1/MBAR-0.8.1-macos-arm64.dmg) 或 [ZIP 压缩包](https://github.com/QiushanHuang/MBAR/releases/download/v0.8.1/MBAR-0.8.1-macos-arm64.zip)，把 `MBAR.app` 拖入「应用程序」再打开。发行包采用 ad-hoc 签名，未经 Apple 公证，建议先[核对校验值](#verify)。
2. 点「打开辅助功能设置」，允许 MBAR 使用辅助功能。回到 MBAR，点「重新检查」。目标应用仍需在「系统设置 → 菜单栏」中获准显示图标。
3. 在「菜单栏应用」中按 ⌘F 搜索，选择每个应用的显示方式。首次启动默认关闭隐藏，新应用默认常驻。

| 显示方式 | 在哪里找到它 |
| --- | --- |
| **常驻菜单栏** | 保留在系统菜单栏。 |
| **收入下拉栏** | 点击 MBAR 箭头即可访问。开启隐藏后，系统菜单栏里原来的图标会收起。 |
| **始终隐藏** | 不进入下拉栏，开启隐藏后也不在系统菜单栏显示。需要时可点设置中应用旁的箭头临时打开。 |

先点「打开下拉栏」试用。确认需要的应用都能打开后，点齿轮回到设置，再打开「启用隐藏」。

> **如何恢复** · 隐藏功能使用 macOS 私有接口。如果系统图标消失，或点时钟无法打开通知中心，请右键点击 MBAR 箭头，选择「显示全部图标」。这会暂停隐藏并保留原来的分类。

### 日常操作

| 目的 | 操作 |
| --- | --- |
| 展开或收起 | 点菜单栏的 MBAR 箭头。未锁定时也可以按 Esc 或点击窗口外。 |
| 打开原生菜单 | 点图标。右键或按住 Control 点按可转发右键操作，具体取决于目标应用。菜单可能出现在屏幕顶端。 |
| 用键盘选择 | 用 Tab 或 Shift-Tab 切换控件，方向键移动，回车或空格打开。 |
| 保持展开 | 点锁形按钮。右键 MBAR →「解锁并收起下拉栏」可直接关闭。 |
| 打开设置 | 点齿轮或右键 MBAR →「设置…」。用 ⌘1、⌘2、⌘3 切换三个页面。 |

### 外观与布局

| [深浅背景与统一取色](docs/images/shelf-29-compare.png) | [自选纯色与渐变](docs/images/shelf-29-gradient.png) |
| --- | --- |
| ![同一组图标在深浅底上的对照](docs/images/shelf-29-compare.png) | ![夜航预设的背景渐变设置](docs/images/shelf-29-gradient.png) |

**想让图标统一变黑或变白**，右键 MBAR →「下拉栏外观预设 → 统一黑白」。需要保留彩色状态提示时，选「静透」。在「外观 → 图标与文字」里，可以让整栏共用一种前景色，也可以按每个项目背后的明暗分别取色。点「对照」同时检查深浅两种背景。

- **外观**提供 12 款预设、6 种材质。可设置纯色、双色渐变、边框和圆角，分别调节背景与图标的不透明度。用「存为新预设…」保留自己的方案。
- **菜单栏应用 → 图标… → 单独设置…** 可为一个应用指定颜色、大小和不透明度。切换预设后仍然有效。选择「全部跟随 → 应用」即可恢复全局设置。
- **下拉栏**可在图标条、网格和列表之间切换，调整项目间距、图标大小、展开位置以及锁定和设置按钮的位置。
- **下拉栏 → 排序…** 支持按名称、跟随系统或自定义拖动顺序。「快照」可以保存和恢复下拉栏顺序。

**系统菜单栏排序需单独确认。**「跟随系统」只读取现有顺序。在「排序… → 系统菜单栏」里确认「应用到系统…」才会写入能唯一匹配的第三方图标位置。MBAR 会先备份，可用「恢复上次位置…」回退。若位置发生冲突，请先「重新读取」。显示全部图标不会撤销排序。

### 选择图标

点击应用旁的「图标…」或下拉栏中缺失的图标。用深浅底预览检查图片，再选择「保留原色」或「随下拉栏着色」。

| 方式 | 行为 |
| --- | --- |
| 自动匹配、手选或导入 | 读取本地应用资源，也可自行导入 PNG、TIFF 或 JPEG。无需录屏权限。「更多操作」可恢复自动匹配或撤销上次修改。 |
| 单个原生快照 | 选「读取当前原生图标」。对已收纳并隐藏的应用，可用「临时显示并读取」。检查预览后点「使用原生快照」。 |
| 补全图标 | 「补全图标…」默认勾选符合条件的缺失项。开始前先核对列表。读取时逐个处理，成功的快照自动保存。中途停止会保留已完成项。 |
| 实时刷新 | 打开「下拉栏 → 刷新可见的原生图标」。仅在下拉栏展开时更新。隐藏项目可显示应用通过辅助功能提供的可识别读数。手选资源和导入图片优先。 |

快照里的数字也会定格。目标应用升级后，旧快照需要重新采集。同一应用的多个菜单项目共用显示分类，暂不支持逐个匹配图标。

<details>
<summary><strong>权限、排障与升级</strong></summary>

- **辅助功能**用于发现项目和打开原生菜单。原生快照和实时图像刷新需要**屏幕录制**权限。MBAR 不采集音频，只保存用户确认的目标裁片。关闭下拉栏即释放实时画面。后台刷新不会为取图而展开隐藏应用。
- **图标适配**覆盖 KeepingYouAwake、MonitorControl、Tailscale、BuhoNTFS Menu、UU 远程、Codex、ScreenPilot、Docker Desktop、绿联 NAS、Macs Fan Control 和 Clash Verge Rev。其他应用可尝试自动匹配、导入或快照。
- **找不到应用**时，先启动目标应用并确认其菜单栏图标已开启，再回到「菜单栏应用」按 ⌘R。更新后若授权失效，请重新授权「应用程序」里的 MBAR 并重启。
- **采集失败**时，检查录屏权限，等图标位置稳定后重试。部分应用不提供可用图像或点击动作，可先「显示全部图标」再从系统菜单栏操作。
- **升级或回退前**，退出 MBAR，备份 `local.qiushan.MBAR` 偏好和 `~/Library/Application Support/MBAR/`。旧版可能读不出新版外观设置。若需撤销系统位置调整，请先在新版中单独恢复。
- **卸载**时，先显示全部图标，退出 MBAR，再移除应用。偏好、图标和备份会保留在本机。

</details>

[构建与诊断](#build) · [本地数据](#data) · [反馈问题](https://github.com/QiushanHuang/MBAR/issues) · [English ↑](#english)

---

<a id="verify"></a>

### Verify the download · 校验下载

Compare the line for your file with [SHA256SUMS.txt](https://github.com/QiushanHuang/MBAR/releases/download/v0.8.1/SHA256SUMS.txt). 在下载目录中执行对应命令，对照同名文件的校验值。

```sh
shasum -a 256 MBAR-0.8.1-macos-arm64.dmg
shasum -a 256 MBAR-0.8.1-macos-arm64.zip
```

<a id="data"></a>

### Local data · 本地数据

| Data · 内容 | Location · 位置 |
| --- | --- |
| Categories, presets, per-app styles and diagnostics · 分类、预设、逐应用外观与诊断 | `local.qiushan.MBAR` in macOS UserDefaults |
| Icon choices and one-step undo · 图标选择与单步撤销 | `~/Library/Application Support/MBAR/IconMappings.json` |
| Imports and saved snapshots · 导入图片和原生快照 | `~/Library/Application Support/MBAR/ImportedIcons/` |
| Last system layout change · 上次系统位置调整的备份 | `~/Library/Application Support/MBAR/MenuBarUndo.plist` |

<a id="build"></a>

### Build from source · 从源码构建

Use Xcode with the macOS 27 SDK and Swift 6.4. Skip the checkout step to build the latest code on the main branch. 以下命令构建发行版源码，跳过 `git switch` 一行即可构建主分支。

```sh
git clone https://github.com/QiushanHuang/MBAR.git
cd MBAR
git switch --detach v0.8.1
swift test
swift test -c release
./scripts/build-app.sh
./dist/MBAR.app/Contents/MacOS/MBAR --diagnostics
```

The script builds `dist/MBAR.app` without installing it. If you add `--items` to diagnostics, redact app identifiers and screen coordinates before sharing. 构建脚本不会安装应用。分享 `--items` 诊断前，请隐去应用标识和屏幕坐标。

[Contributing · 参与贡献](CONTRIBUTING.md) · [Changelog · 更新记录](CHANGELOG.md) · [Icon sources · 图标来源](docs/icon-extraction.md) · [Third-party notices · 第三方声明](THIRD_PARTY_NOTICES.md)

Created by [Qiushan](https://github.com/QiushanHuang) and [contributors](CONTRIBUTORS.md) · [GPL-3.0](LICENSE)
