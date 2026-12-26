<p align="center"><img src="docs/images/mbar-icon.png" width="84" alt="MBAR"></p>
<h1 align="center">MBAR</h1>
<p align="center">
  <strong>Keep the icons you need in sight. Put the rest one click away.</strong><br>
  常用图标留在菜单栏，其他工具收进一个箭头。
</p>
<p align="center">
  <a href="#english">English</a> · <a href="#中文">简体中文</a> ·
  <a href="https://github.com/QiushanHuang/MBAR/releases/tag/v0.8.3">v0.8.3</a> · macOS 27 · Apple Silicon · <a href="LICENSE">GPL-3.0</a>
</p>
<p align="center">
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.3/MBAR-0.8.3-macos-arm64.dmg"><strong>Download DMG · 下载安装包</strong></a>　·　
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.3/MBAR-0.8.3-macos-arm64.zip">ZIP</a>　·　
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.3/SHA256SUMS.txt">SHA-256</a>　·　
  <a href="docs/releases/v0.8.3.md">What's new · 更新说明</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/shelf-tour.png">
    <img src="docs/images/shelf-tour.gif" width="100%" alt="A row of menu bar tools cycles through Nightfall, Linen, Dusk and Mono · 同一排图标依次展示夜航、素纸、暮色和统一黑白">
  </picture>
  <br>
  <sub>Four of twelve presets, illustrated · 12 款预设中的 4 款，动画演示　<a href="docs/images/shelf-tour.png">Still image · 静态图</a></sub>
</p>

## English

MBAR is a menu bar manager for macOS 27. Click its arrow to see a shelf of tools, then click an icon to open the app’s own menu. The interface is in **Simplified Chinese**. This guide uses the labels you’ll see on screen.

### Why I built MBAR

I want to see my connection status all day. I only need the display controls when I plug in a monitor. Both apps need to keep running, but only one needs a permanent place in the menu bar.

On macOS 27, building a second row of icons turned out to be surprisingly hard. In MBAR’s tests, the system drew multiple items together through `MenuBarAgent`. Accessibility could locate a button and tell MBAR how to press it, but it didn’t supply a live image of each hidden icon.

MBAR handles the two jobs separately. **The shelf draws the icon. The original app handles the click.** MBAR first looks for menu artwork in the installed app. You can pick another image or request a snapshot. If an app exposes a usable status signal, the shelf can reflect it. A saved snapshot alone stays still. [How icon discovery works](docs/icon-extraction.md)

### Install

1. Download the [DMG](https://github.com/QiushanHuang/MBAR/releases/download/v0.8.3/MBAR-0.8.3-macos-arm64.dmg) or [ZIP](https://github.com/QiushanHuang/MBAR/releases/download/v0.8.3/MBAR-0.8.3-macos-arm64.zip). [Check the SHA-256](#verify) before opening. The Apple Silicon build is ad-hoc signed and has no Apple notarization.
2. Quit any older copy. Move `MBAR.app` to Applications and launch it there. Look for the menu bar arrow. MBAR has no Dock icon.
3. Click **打开辅助功能设置**. If MBAR is already listed, turn it on. Otherwise drag the app from the floating guide into the permissions list, or click **+** and drag it into the file chooser. Confirm in macOS.

**Already enabled but still blocked after updating?** Right-click MBAR → **重新授权辅助功能…**. Confirm only if you want to clear the current user’s Accessibility record for all copies sharing MBAR’s identifier. Hiding pauses. Screen Recording and icon choices stay intact. Allow MBAR again, then re-enable hiding if needed. [See the guide](docs/releases/v0.8.3.md#english)

### Set up your first shelf

Leave each target app enabled in **System Settings → Menu Bar**. In MBAR, press ⌘1, search with ⌘F and choose a category.

| Setting | What you get when hiding is on |
| --- | --- |
| **常驻菜单栏** | The icon stays in the menu bar. This is the default. |
| **收入下拉栏** | Find the tool on the shelf, under the MBAR arrow. |
| **始终隐藏** | The icon stays out of both places. Use the arrow beside its name in Settings for temporary access. |

Try **打开下拉栏** first. Click the gear to return, then enable **启用隐藏**. Hiding starts off.

> **Recovery** · Hiding uses a private macOS interface. If icons disappear unexpectedly or the clock stops opening Notification Center, right-click MBAR → **显示全部图标**. This pauses hiding and keeps your categories.

### Make an icon that tells you something

<p align="center"><img src="docs/images/awake-cup.png" width="270" alt="KeepingYouAwake example on light and dark backgrounds. Empty cup on the left, filled cup on the right."></p>

Open **菜单栏应用 → 图标… → 图标工坊…**. Keep the saved icon, choose a system symbol or draw your own. For **KeepingYouAwake**, choose **跟随防休眠** to show an empty cup at rest and a filled cup while sleep prevention is active. A question mark means the state could not be confirmed.

Try “a fine-line fan that fills and spins on hover” under **AI 创作**. Generate on device when Apple’s model is available, use **本地匹配** for built-in keyword matching, or copy the prompt to an AI assistant and paste its JSON response. Preview both states before choosing **应用到下拉栏**. A generic local toggle records successful primary clicks in MBAR for this session. It cannot verify an arbitrary app’s internal state.

[Icon Studio and MCP](docs/icon-studio.md#english) · [Codex Skill](skills/mbar-icon-studio/SKILL.md) · [Five example recipes](skills/mbar-icon-studio/examples)

### Arrange and style

| [Shelf · ⌘2](docs/images/shelf-31-layout.png) | [Appearance · ⌘3](docs/images/shelf-29-gradient.png) |
| --- | --- |
| ![Strip, grid and list layout controls](docs/images/shelf-31-layout.png) | ![Gradient and opacity controls](docs/images/shelf-29-gradient.png) |
| Choose an icon strip, grid or list. Set spacing, scale and placement. | Adjust the background, foreground, opacity, outline and corners. Save a copy with **存为新预设…**. |

Right-click MBAR → **下拉栏外观预设 → 统一黑白** for a shared foreground. Try **静透** to preserve colored indicators. Use **对照** for [side-by-side previews](docs/images/shelf-29-compare.png). **图标… → 单独设置…** overrides color, opacity and size per app. Reset with **全部跟随 → 应用**.

<details>
<summary><strong>Ordering, shortcuts and recovery</strong></summary>

- **下拉栏 → 排序…** sorts by name, follows macOS or lets you drag items and save a snapshot. Following macOS only reads the order.
- **系统菜单栏 → 应用到系统…** requires separate confirmation and writes eligible third-party positions to macOS preferences. **恢复上次位置…** restores the previous positions if there is no conflict. Showing all icons does not undo ordering.
- Right-click or Control-click an icon for its secondary action, if supported. The original menu may open at the top of the display.
- Use Tab or Shift-Tab to enter the shelf, arrow keys to move, Return or Space to open and Esc to dismiss. The lock keeps it open. Right-click MBAR → **解锁并收起下拉栏** to unlock and close.
- If an app is missing, launch it, confirm its menu bar icon is enabled and press ⌘R on the Apps pane.

</details>

<details>
<summary><strong>Icon sources, privacy and limitations</strong></summary>

- **图标…** lists local resources. Choose an image or import PNG, TIFF or JPEG without Screen Recording permission. **更多操作** offers automatic matching and one-step undo. Multiple items from one app share a category and cannot yet be mapped individually.
- **读取当前原生图标** captures a visible icon. **临时显示并读取** briefly reveals one collected app. Confirm the preview to save it. App updates can invalidate snapshots.
- **补全图标…** preselects eligible missing items. Review the list first. Each successful crop is saved automatically, and stopping keeps completed items.
- **刷新可见的原生图标** samples while the shelf is open. Passive refresh never reveals hidden apps. Hand-picked artwork and imports take priority. Some apps expose CPU, GPU, battery, memory or transfer readings through Accessibility.
- Screen Recording is optional for native image capture and refresh. MBAR records no audio and releases live frames on close. Recipes stay local. External AI assistants receive only what you choose to share.

</details>

[Build](#build) · [Local data](#data) · [Report an issue](https://github.com/QiushanHuang/MBAR/issues)

---

## 中文

MBAR 是一款适用于 macOS 27 的菜单栏管理工具。点菜单栏上的箭头，展开收纳的图标。再点一个图标，打开原应用的菜单。

### 为什么做 MBAR

我想随时看见网络连接状态，但只有接上外接显示器时，才需要调整屏幕。两个应用都得一直运行，却没必要一直占着菜单栏的两个位置。

到了 macOS 27，想把图标收进第二排，遇到了一个意外的难题。在 MBAR 的实测中，系统通过 `MenuBarAgent` 集中绘制多个菜单项。辅助功能可以帮我们找到按钮、触发点击，却没有给出每个隐藏图标的实时图像。以前按独立窗口逐个取图的办法，在这里很难可靠复用。

于是 MBAR 把两件事分开。**下拉栏负责显示图标，原应用负责响应点击。** MBAR 优先从应用资源中寻找菜单栏图形。找不到时，可以自己选图，也可以在图标可见时保存快照。应用愿意提供状态读数时，再用这些信号驱动图标变化。比如，咖啡杯的图片能告诉你它是哪个应用，杯子现在该不该填满，还要看防休眠是否真的开启。[了解图标的来源和限制](docs/icon-extraction.md)

### 安装

1. 下载 [DMG 安装包](https://github.com/QiushanHuang/MBAR/releases/download/v0.8.3/MBAR-0.8.3-macos-arm64.dmg) 或 [ZIP 压缩包](https://github.com/QiushanHuang/MBAR/releases/download/v0.8.3/MBAR-0.8.3-macos-arm64.zip)，先[核对校验值](#verify)。当前版本适用于 Apple Silicon，采用 ad-hoc 签名，未经 Apple 公证。
2. 先退出旧版，把 `MBAR.app` 拖入「应用程序」，从那里启动。MBAR 常驻菜单栏，不占用程序坞。
3. 点「打开辅助功能设置」。列表里已有 MBAR 就打开开关。没有的话，把浮窗里的应用图标拖进列表。若系统不接受拖放，点「＋」再拖进文件选择窗口。最后由你在 macOS 中确认。

**更新后开关已打开却仍提示未授权？** 右键 MBAR →「重新授权辅助功能…」。确认后会暂停隐藏，重置当前用户对同标识 MBAR 副本的辅助功能记录，保留屏幕录制权限和图标分类。重新允许后，按需打开「启用隐藏」。[查看授权向导](docs/releases/v0.8.3.md#中文)

### 第一次收纳

先在「系统设置 → 菜单栏」中允许目标应用显示图标。回到 MBAR，按 ⌘1 进入「菜单栏应用」，用 ⌘F 查找应用并选择分类。

| 显示方式 | 开启隐藏后的效果 |
| --- | --- |
| **常驻菜单栏** | 保留在系统菜单栏。新应用默认使用这一项。 |
| **收入下拉栏** | 点击 MBAR 箭头就能找到。 |
| **始终隐藏** | 两处都不显示。需要时，可在设置中点击应用旁的箭头临时打开。 |

首次启动默认关闭隐藏。先点「打开下拉栏」试用，确认图标和操作都合适，再点齿轮回到设置，打开「启用隐藏」。

> **如何恢复** · 隐藏功能使用 macOS 私有接口。如果系统图标意外消失，或点时钟无法打开通知中心，右键 MBAR →「显示全部图标」即可暂停隐藏并保留分类。

### 让图标显示状态

<p align="center"><img src="docs/images/icon-studio.png" width="540" alt="KeepingYouAwake 图标工坊，预览开启时的实心咖啡杯"></p>

在「菜单栏应用 → 图标… → 图标工坊…」里，可以沿用原图、选择系统符号，或导入自绘图形。以 **KeepingYouAwake** 为例，选择「跟随防休眠」，关闭时显示空杯，开启时显示实心杯。无法确认时会显示问号。

在「AI 创作」里试试这句话。

> 保留咖啡杯的轮廓。关闭时空心，开启时填满并加两道蒸汽，鼠标移入时轻轻跳动。深色底上用白色，浅色底上用黑色。

本机 Apple 智能模型可用时可以直接生成。也可以点「本地匹配」按内置关键词试做，或点「复制提示词」交给 Codex 等 AI，再用「粘贴 AI 方案」导入 JSON。检查深浅底和两种状态，满意后点「应用到下拉栏」。

「本地切换」只记住本次运行中由 MBAR 成功转发的左键操作。只有具备对应状态信号的适配才反映应用实际状态。

[图标工坊与 MCP 指南](docs/icon-studio.md#中文) · [Codex Skill](skills/mbar-icon-studio/SKILL.md) · [五个示例](skills/mbar-icon-studio/examples)

### 调整布局和配色

| [下拉栏 · ⌘2](docs/images/shelf-31-layout.png) | [外观 · ⌘3](docs/images/shelf-29-gradient.png) |
| --- | --- |
| ![图标条、网格和列表](docs/images/shelf-31-layout.png) | ![夜航预设的渐变与透明度](docs/images/shelf-29-gradient.png) |
| 选择图标条、网格或列表，调整间距、大小和位置。 | 选择材质、渐变、前景色、透明度、边框和圆角，用「存为新预设…」保留方案。 |

右键 MBAR →「下拉栏外观预设 → 统一黑白」即可统一图标颜色。若要保留彩色提示，选「静透」。用「对照」[并排看深浅底](docs/images/shelf-29-compare.png)。单个应用可在「图标… → 单独设置…」中调整颜色、大小和不透明度，选「全部跟随 → 应用」恢复全局设置。

<details>
<summary><strong>排序、快捷键与恢复</strong></summary>

- 「下拉栏 → 排序…」支持按名称、跟随系统或自定义拖动。「快照」可以保存和恢复下拉栏顺序。「跟随系统」只读取当前顺序。
- 在「系统菜单栏」中另行确认「应用到系统…」才会写入可唯一匹配的第三方图标位置。MBAR 会先备份。若没有冲突，可点「恢复上次位置…」回退。「显示全部图标」不撤销排序。
- 右键或按住 Control 点按图标可以转发右键动作，具体取决于目标应用。原生菜单可能出现在屏幕顶端。
- Tab 或 Shift-Tab 进入下拉栏，方向键移动，回车或空格打开，Esc 收起。锁定后，右键 MBAR →「解锁并收起下拉栏」即可关闭。
- 找不到应用时，先启动它并检查系统菜单栏开关，再回到「菜单栏应用」按 ⌘R 刷新。

</details>

<details>
<summary><strong>图标来源、权限及限制</strong></summary>

- 点「图标…」选择本地资源，或导入 PNG、TIFF、JPEG，无需录屏。「更多操作」可以恢复自动匹配或撤销上次修改。同一应用的多个菜单项目共用分类，暂不支持逐个匹配图标。
- 「读取当前原生图标」会截取可见图标。「临时显示并读取」可短暂显示一个收纳项。确认预览后才保存。应用升级可能导致快照失效。
- 「补全图标…」默认勾选符合条件的缺失项。开始前请核对选择。有效裁片逐个自动保存，停止后保留已完成项。
- 「刷新可见的原生图标」只在下拉栏展开期间工作，不会主动展开隐藏项取图。手选资源和导入图片优先。部分应用通过辅助功能提供 CPU、GPU、内存、电量或传输速度读数。
- 原生图像采集和刷新需要屏幕录制权限。MBAR 不采集音频，收起后释放实时画面。图标方案保存在本地，使用外部 AI 时由你决定分享什么。

</details>

[构建与诊断](#build) · [本地数据](#data) · [反馈问题](https://github.com/QiushanHuang/MBAR/issues) · [English ↑](#english)

---

<a id="verify"></a>

### Verify a download · 核对下载文件

Run the command for your download and compare the result with [SHA256SUMS.txt](https://github.com/QiushanHuang/MBAR/releases/download/v0.8.3/SHA256SUMS.txt). 在下载目录里执行对应命令，对照同名文件的校验值。

```sh
shasum -a 256 MBAR-0.8.3-macos-arm64.dmg
shasum -a 256 MBAR-0.8.3-macos-arm64.zip
```

<a id="data"></a>

### Local data and rollback · 数据与回退

| Data · 内容 | Location · 位置 |
| --- | --- |
| Categories, recipes, presets and diagnostics · 分类、工坊方案、预设和诊断 | macOS UserDefaults · `local.qiushan.MBAR` |
| Icon mappings and undo · 图标选择与单步撤销 | `~/Library/Application Support/MBAR/IconMappings.json` |
| Imported images and saved crops · 导入图片和快照 | `~/Library/Application Support/MBAR/ImportedIcons/` |
| Last system layout backup · 上次系统位置备份 | `~/Library/Application Support/MBAR/MenuBarUndo.plist` |

Before downgrading, restore any system position changes, quit MBAR and back up both locations. Older versions may ignore newer recipes. To uninstall, show all icons, quit and remove the app.

回退前，先按需恢复系统图标位置，再退出 MBAR，备份偏好与应用支持目录。旧版可能无法识别新方案。卸载时先显示全部图标，退出后再移除应用。

<a id="build"></a>

### Build · 源码构建

Use Xcode with the macOS 27 SDK and Swift 6.4. Omit the tag checkout for the latest main branch. 以下命令构建发行版，跳过 `git switch` 一行即可构建主分支。

```sh
git clone https://github.com/QiushanHuang/MBAR.git
cd MBAR
git switch --detach v0.8.3
swift test
swift test -c release
./scripts/build-app.sh
./dist/MBAR.app/Contents/MacOS/MBAR --diagnostics
```

The script creates `dist/MBAR.app` without installing it. Review app identifiers and coordinates before sharing diagnostics with `--items`. 构建脚本不会安装应用。分享 `--items` 诊断前，请隐去应用标识和坐标。

[Contributing · 参与贡献](CONTRIBUTING.md) · [Changelog · 更新记录](CHANGELOG.md) · [Third-party notices · 第三方声明](THIRD_PARTY_NOTICES.md)

Created by [Qiushan](https://github.com/QiushanHuang) and [contributors](CONTRIBUTORS.md) · [GPL-3.0](LICENSE)
