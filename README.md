<p align="center"><img src="docs/images/mbar-icon.png" width="82" alt="MBAR"></p>
<h1 align="center">MBAR</h1>
<p align="center"><strong>Keep the menu bar quiet. Open the tools you need from one arrow.</strong><br>
macOS 27 · Apple silicon · English &amp; Simplified Chinese</p>

<p align="center">
  <a href="#english"><img src="docs/images/badges/english.svg" alt="English" height="32"></a>
  <a href="#中文"><img src="docs/images/badges/chinese.svg" alt="简体中文" height="32"></a>
  <a href="https://github.com/QiushanHuang/MBAR/releases/tag/v0.8.7"><img src="docs/images/badges/release.svg" alt="v0.8.7" height="32"></a>
</p>
<p align="center">
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.7/MBAR-0.8.7-macos-arm64.dmg"><img src="docs/images/badges/dmg.svg" alt="Download DMG" height="32"></a>
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.7/MBAR-0.8.7-macos-arm64.zip"><img src="docs/images/badges/zip.svg" alt="ZIP" height="32"></a>
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.7/SHA256SUMS.txt"><img src="docs/images/badges/sha.svg" alt="SHA-256" height="32"></a>
  <a href="docs/releases/v0.8.7.md#english"><img src="docs/images/badges/new.svg" alt="What’s new" height="32"></a>
  <a href="#quick-start"><img src="docs/images/badges/guide.svg" alt="Quick start" height="32"></a>
</p>

## English

MBAR puts selected menu bar apps on a second row called the **shelf**. Click the arrow to open it. Click an icon to use the original app’s menu. Your apps keep running, and the tools you check at a glance can stay in the menu bar.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/shelf-tour-en.png">
    <img src="docs/images/shelf-tour-en.gif" width="100%" alt="The same row of icons changes from Nightfall to Linen, Dusk and Mono.">
  </picture>
  <br><sub>Four of the twelve shelf presets, illustrated. <a href="docs/images/shelf-tour-en.png">View a still frame</a></sub>
</p>

### Why I built MBAR

I want to see my network speed all day. I only need the display controls when I plug in a monitor. On a smaller screen, those two icons compete for the same space.

On macOS 27, I ran into a second problem. In my tests, `MenuBarAgent` drew several apps’ items together. Accessibility could find a button and press it, yet there was no reliable way to ask for a live copy of every hidden icon.

That led to a simple split. **MBAR draws the shelf. The original app handles the click.** MBAR can use the app’s bundled artwork, a snapshot, a status reading or a design you make. An icon can keep its familiar shape even when its original pixels are unavailable.

<a id="install"></a>

### Quick start

1. **Install.** Download the DMG or ZIP above and [verify it](#verify). Quit any older copy, move `MBAR.app` to Applications and open it there. Look for the arrow in the menu bar. The build is ad-hoc signed and has no Apple notarization.
2. **Choose a language.** Right-click the arrow or use the globe at the bottom of Settings. Choose **System Default**, **English** or **Simplified Chinese**. The interface updates immediately. Your saved names and recipes stay intact.
3. **Allow Accessibility.** Choose **Open Accessibility Settings**. Turn on MBAR, or drag it from the floating guide into the list. If macOS rejects the drop, click **+** and drag it into the file chooser.
4. **Pick one app.** Keep its icon enabled in **System Settings → Menu Bar**. In **Menu Bar Apps** (⌘1), search with ⌘F, choose **Move to Shelf** and try **Open Shelf**. Then turn on **Enable hiding** when you’re ready.

| Location | What happens with hiding enabled |
| --- | --- |
| **Keep in Menu Bar** | The icon stays where it is. This is the default. |
| **Move to Shelf** | Open it from MBAR’s arrow. Use **Live on Open** for an eligible app that needs its original icon visible while refreshing. |
| **Always Hide** | Keep it out of both rows. Use the shortcut beside its name in Settings for temporary access. |

> **Need your icons back?** Right-click MBAR → **Show All Icons**. This pauses hiding and keeps your choices. Hiding uses a private macOS interface and can affect system items or Notification Center.

### Find a missing icon or keep it current

| What you see | What to try |
| --- | --- |
| An app is missing | Launch it, check that its menu bar item is enabled, then press **⌘R** in Menu Bar Apps. This also rescans artwork and preserves manual choices. |
| The artwork is missing or outdated | Open **Icon…** and click **Capture Native Icon** for a visible item or **Reveal and Capture** for a hidden one. This works even with **Always Hide**. Check the preview, then click **Use Snapshot** to save it. |
| Several icons are missing | **Fill Icons…** lets you review eligible apps first. It saves each successful snapshot. Stopping keeps completed items. |
| A meter or indicator is frozen | In **Shelf** (⌘2), enable **Refresh visible native icons**. For an eligible hidden app, confirm **Live on Open** in Menu Bar Apps. It appears in the menu bar while the shelf is open and returns to hiding when you close it. |

For a single request, MBAR locates the original across displays, opens the system overflow if needed and restores the original visibility. You can also **Rescan** local resources or import PNG, TIFF or JPEG files.

A snapshot stays still. Some apps expose fresh percentages or transfer speeds through Accessibility. Native capture needs Screen Recording access. Closed or continuously hidden items may provide no live pixels. Apps with several menu items share one location and cannot yet have separate mappings. [How native reading works](docs/icon-extraction.md#english)

<details>
<summary><strong>Allow screen capture with the drag guide</strong></summary>

<p align="center"><img src="docs/images/086-en-screen-access.png" width="382" alt="Screen Recording guide with a draggable MBAR.app card"></p>

If macOS denies a snapshot or batch request, MBAR opens [Screen &amp; System Audio Recording](https://support.apple.com/guide/mac-help/mchld6aa7d23/mac) and shows a floating card. If MBAR is already listed, turn it on. Otherwise drag the card into the list. If the list rejects the drop, click **+** and drag the card into the file chooser. Return to MBAR and retry. If macOS asks, use **Quit & Reopen** or **Restart MBAR**. The in-app button returns to the same icon after launch. Save or discard any unsaved preview first.

Right-click the menu bar arrow → **Screen Recording Guide…** to open the guide at any time. Both the floating guide and the original window offer a draggable card. Background refresh never opens the guide by itself.

</details>

### Make an icon that tells you something

Open **Menu Bar Apps → Icon… → Icon Studio…**. Try a fan that spins on hover or a coffee cup that fills when sleep prevention is active.

| Choose a starting point | Draw on top of it |
| --- | --- |
| ![Icon Library showing eighteen built-in designs](docs/images/084-en-library.png) | ![A red star drawn over a cup, previewed on light and dark backgrounds](docs/images/084-en-canvas.png) |
| **Icon Library** has 18 presets. Hover to see the alternate state, then click to try one. | Use **Draw…** beside either state. Edit the base or add a stroke, shape or colored stamp in **Accents**. |

- **Reuse a design.** Choose **Save to Library…** to name it. In **My Icons**, search, rename or update a saved design. **Apply to Shelf** changes the current app. Library edits leave already-applied copies alone.
- **Choose a signal.** Hover and press follow the pointer. **Local toggle** remembers successful primary clicks through MBAR for this session. **Sleep status** checks KeepingYouAwake’s own signal. A question mark means MBAR could not confirm its state. Reduce Motion keeps state changes and stops animation.
- **Start with words.** Open **Create with AI → Fill In a Template…**. Pick one of eight briefs, edit the subject, weight and color, then use **Match Keywords**, **Generate on Mac** when available, or **Copy Prompt** and **Paste AI Recipe**. Review the preview before applying. **Skill & MCP** provides a copyable Skill and configuration for an optional local, read-only server.

<p align="center">
  <a href="docs/icon-studio.md#english"><img src="docs/images/badges/studio.svg" alt="Icon Studio" height="32"></a>
  <a href="skills/mbar-icon-studio/SKILL.md"><img src="docs/images/badges/skill.svg" alt="Skill" height="32"></a>
  <a href="docs/icon-studio.md#mcp"><img src="docs/images/badges/mcp.svg" alt="MCP" height="32"></a>
  <a href="skills/mbar-icon-studio/examples"><img src="docs/images/badges/examples.svg" alt="JSON × 6" height="32"></a>
</p>

### Adjust the two rows

| Shelf → Spacing → Shelf & Menu Bar… | Appearance (⌘3) |
| --- | --- |
| ![Independent sliders with live sample rows for the shelf and menu bar](docs/images/084-en-spacing.png) | ![Previewing the same icons on light and dark glass](docs/images/084-en-appearance.png) |

Choose **Separate** for two sliders or **Linked** for one value from 0 to 24 pt. The shelf changes when you apply. Menu bar changes require confirmation and affect compatible third-party apps after they reopen. MBAR leaves running apps alone. Wi-Fi, the clock and other system items keep their own spacing. **Restore Menu Bar…** restores the values saved before the first change.

Choose a strip, grid or list in **Shelf**. In **Appearance**, adjust backgrounds, gradients, opacity, borders and icon colors. Try **Mono** for one foreground or **Quiet Glass** to retain color accents. **Icon… → Customize…** adjusts one app.

<details>
<summary><strong>Shortcuts, ordering and permission recovery</strong></summary>

- Use Tab or Shift-Tab to enter the shelf, arrow keys to move, Return or Space to open and Esc to dismiss. Right-click for a secondary action if the app has one. The lock keeps the shelf open.
- **Shelf → Reorder…** sorts by name, follows macOS or saves a custom order. **System Menu Bar → Apply to System…** separately confirms changes to eligible positions. Use **Restore Positions…** before downgrading if needed.
- Already enabled but blocked after an update? Right-click MBAR → **Reauthorize Accessibility…**. Confirm only to clear the current user’s Accessibility record for all MBAR copies with this identifier. Allow MBAR again and resume hiding. Screen Recording access and icon choices are preserved.

</details>

### Verify

Compare the hash for your download with **SHA-256** above. Run the matching command in your download folder.

```sh
shasum -a 256 MBAR-0.8.7-macos-arm64.dmg
shasum -a 256 MBAR-0.8.7-macos-arm64.zip
```

<a id="data"></a>

<details>
<summary><strong>Privacy, local data and removal</strong></summary>

Live frames are held in memory while the shelf is open. MBAR captures no audio. Matching and the optional Apple model run locally. A copied AI prompt contains your brief and recipe. Review it before sharing it with an external assistant.

| Location | Contents |
| --- | --- |
| `local.qiushan.MBAR` in UserDefaults | Language, categories, presets, icon library, applied recipes and diagnostics |
| `~/Library/Application Support/MBAR/` | `IconMappings.json`, `ImportedIcons/`, `MenuBarUndo.plist` and `MenuSpacingUndo.plist` |

Before removing MBAR, restore any system spacing and positions you want to undo, show all icons, quit, then remove the app. System preferences persist after removal. Back up both locations before downgrading.

</details>

### Build

<details>
<summary><strong>Build the tagged release with Xcode, the macOS 27 SDK and Swift 6.4</strong></summary>

```sh
git clone https://github.com/QiushanHuang/MBAR.git
cd MBAR
git switch --detach v0.8.7
swift test
swift test -c release
./scripts/build-app.sh
./dist/MBAR.app/Contents/MacOS/MBAR --diagnostics
```

The script creates `dist/MBAR.app` without installing it. Redact app identifiers and coordinates before sharing `--items` diagnostics.

</details>

<p align="center">
  <a href="#build"><img src="docs/images/badges/build.svg" alt="Build" height="32"></a>
  <a href="CHANGELOG.md"><img src="docs/images/badges/changelog.svg" alt="Changelog" height="32"></a>
  <a href="https://github.com/QiushanHuang/MBAR/issues"><img src="docs/images/badges/issues.svg" alt="Report an issue" height="32"></a>
  <a href="CONTRIBUTING.md"><img src="docs/images/badges/contribute.svg" alt="Contribute" height="32"></a>
  <a href="LICENSE"><img src="docs/images/badges/license.svg" alt="GPL-3.0" height="32"></a>
</p>

Created by [Qiushan](https://github.com/QiushanHuang) and [contributors](CONTRIBUTORS.md) · [Third-party notices](THIRD_PARTY_NOTICES.md)

---

## 中文

<p align="center">
  <a href="#中文"><img src="docs/images/badges/chinese.svg" alt="简体中文" height="32"></a>
  <a href="#english"><img src="docs/images/badges/english.svg" alt="English" height="32"></a>
  <a href="https://github.com/QiushanHuang/MBAR/releases/tag/v0.8.7"><img src="docs/images/badges/release.svg" alt="v0.8.7" height="32"></a>
</p>

**常用图标留在菜单栏，其他工具收进一个箭头。** MBAR 是一款适用于 Apple 芯片 Mac 的 macOS 27 菜单栏管理工具。点箭头展开下拉栏，再点图标就能使用原应用的菜单。收纳图标后，应用仍会继续运行。

<p align="center">
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.7/MBAR-0.8.7-macos-arm64.dmg"><img src="docs/images/badges/dmg-cn.svg" alt="下载 DMG" height="32"></a>
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.7/MBAR-0.8.7-macos-arm64.zip"><img src="docs/images/badges/zip.svg" alt="ZIP" height="32"></a>
  <a href="https://github.com/QiushanHuang/MBAR/releases/download/v0.8.7/SHA256SUMS.txt"><img src="docs/images/badges/sha.svg" alt="SHA-256" height="32"></a>
  <a href="docs/releases/v0.8.7.md#中文"><img src="docs/images/badges/new-cn.svg" alt="更新说明" height="32"></a>
  <a href="#快速上手"><img src="docs/images/badges/guide-cn.svg" alt="快速上手" height="32"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/shelf-tour-zh.png">
    <img src="docs/images/shelf-tour-zh.gif" width="100%" alt="同一排图标依次切换夜航、素纸、暮色和统一黑白四款外观。">
  </picture>
  <br><sub>12 款下拉栏预设中的 4 款。<a href="docs/images/shelf-tour-zh.png">查看静态图</a></sub>
</p>

### 为什么做 MBAR

我想随时看到网速，显示器控制却只有接上外接屏时才用得上。两个应用都要常开，屏幕一小，它们就开始争菜单栏里有限的位置。

到了 macOS 27，把一排原生图标收进下拉栏又多了一道难题。实测发现，系统通过 `MenuBarAgent` 集中绘制多个应用的菜单项。辅助功能可以找到按钮、触发点击，却很难稳定地拿到每个隐藏图标的实时画面。

于是我把这两件事分开处理。**下拉栏负责显示图标，原应用负责响应点击。** MBAR 可以从已安装的应用中寻找菜单栏图形，也可以使用快照、应用提供的状态读数或你自己画的图标。比如，认出一只咖啡杯靠的是图形，判断它现在该不该填满，则需要知道防休眠是否真的开启。

<a id="安装"></a>

### 快速上手

1. **安装。** 下载上方的 DMG 或 ZIP，[核对校验值](#校验下载文件)。退出旧版，把 `MBAR.app` 放进「应用程序」并从那里打开，在菜单栏找箭头。发行包使用临时签名，未经 Apple 公证。
2. **选择语言。** 右键点箭头，或点设置底部的地球图标，选择「跟随系统」「English」或「简体中文」。界面立即切换，已保存的名称和图标方案保持原样。
3. **允许辅助功能。** 点「打开辅助功能设置」。如果列表里有 MBAR，直接打开开关。否则把悬浮向导里的应用拖进列表。系统不接受拖放时，点「+」再拖进文件选择窗口。
4. **先试一个应用。** 在「系统设置 → 菜单栏」中允许它显示。进入「菜单栏应用」（⌘1），按 ⌘F 搜索，选「收入下拉栏」。先点「打开下拉栏」试用，确认后再打开「启用隐藏」。

| 显示位置 | 启用隐藏后的效果 |
| --- | --- |
| **常驻菜单栏** | 保持原位，这是默认选项。 |
| **收入下拉栏** | 点 MBAR 箭头即能找到。符合条件的应用可另选「打开时显示并刷新」。 |
| **始终隐藏** | 菜单栏和下拉栏都不显示。需要时，从设置里应用名旁的快捷入口临时打开。 |

> **图标意外消失了？** 右键点 MBAR，选「显示全部图标」。隐藏会暂停，分类仍保留。隐藏功能依赖 macOS 私有接口，也可能影响系统项目或通知中心。

### 找回漏掉的图标，让状态及时更新

| 遇到的情况 | 操作 |
| --- | --- |
| 应用没出现在列表里 | 启动应用，确认它的菜单栏图标已打开。在「菜单栏应用」按 **⌘R**，同时重扫应用和图标资源。已手选的图标会保留。 |
| 图标缺失或仍是旧图 | 点「图标…」。已显示的项目点「读取原生图标」，已收纳或「始终隐藏」的项目点「临时显示并读取」。确认预览后点「使用原生快照」。 |
| 好几个图标都缺失 | 点「补全图标…」，先检查勾选清单。每个成功读取的快照会自动保存，中途停止也保留已完成的项目。 |
| 仪表或状态图标停在旧画面 | 在「下拉栏」（⌘2）打开「刷新可见的原生图标」。如果原图标已收纳，可在「菜单栏应用」为它确认「打开时显示并刷新」。展开期间原图标也会在菜单栏出现，收起后恢复隐藏。 |

手动读取单个图标时，MBAR 会跨屏定位原图标，必要时临时展开系统折叠区，读完再恢复原来的显隐。也可点「重新扫描」查找本地资源，或导入 PNG、TIFF、JPEG。

快照只记录当时的画面。部分应用会通过辅助功能提供百分比或传输速度。读取原生图像需要屏幕录制权限。持续隐藏或已经退出的项目可能没有实时画面。同一应用的多个菜单项共用分类，暂不支持逐项指定图标。[图标来源和读取边界](docs/icon-extraction.md)

<details>
<summary><strong>如何从浮窗拖入 MBAR 并允许录屏</strong></summary>

<p align="center"><img src="docs/images/086-zh-screen-access.png" width="332" alt="屏幕录制向导，卡片上的 MBAR.app 可直接拖动"></p>

手动读取或批量补全遇到录屏权限拒绝时，MBAR 会打开[录屏与系统录音](https://support.apple.com/zh-cn/guide/mac-help/mchld6aa7d23/mac)并弹出悬浮卡片。已有 MBAR 就打开开关。没有时，把卡片拖进列表。列表不接受拖放时，先点「＋」，再把卡片拖到文件选择窗口。完成后回到 MBAR 重试。若系统要求重启，可以选择系统的「退出并重新打开」，或点「重启 MBAR」。应用内重启会回到原图标页。有未保存的预览时，请先保存或放弃。

也可以右键点菜单栏箭头 →「录屏授权向导…」。浮窗和原操作窗口里的卡片都能拖动，后台刷新不会自动弹出向导。

</details>

### 让一枚图标表达状态

打开「菜单栏应用 → 图标… → 图标工坊…」。可以试试鼠标移入时旋转的风扇，或开启防休眠后变成实心的咖啡杯。

| 从预设起步 | 动手改一笔 |
| --- | --- |
| ![图标库内的 18 个预设](docs/images/084-zh-library.png) | ![在咖啡杯右上角加红色星星，同时查看浅色和深色效果](docs/images/084-zh-canvas.png) |
| 「图标库」提供 18 个预设。移入查看另一种状态，点按试用。 | 在任一状态旁点「绘制…」。可以重画底图，也可切到「点缀」，叠加笔画、几何形状或彩色印章。 |

- **反复使用喜欢的设计。** 点「存入图标库…」命名，以后在「我的图标」里搜索、改名或替换。「应用到下拉栏」只修改当前应用，改动库里的方案不会连带更改已应用的副本。
- **选对状态来源。** 悬停和按下跟随鼠标。「本地切换」记录本次会话内 MBAR 成功转发的左键操作。「跟随防休眠」读取 KeepingYouAwake 自身的状态，无法确认时显示问号。启用系统的「减少动态效果」后，状态仍会切换，动画会停用。
- **从一句话开始。** 进入「AI 创作 → 填写模板…」，从 8 种模板里任选一种，修改主体、线条粗细和颜色。可用「本地匹配」、设备支持时的「本机 AI 生成」，也可以「复制提示词」交给外部助手，再「粘贴 AI 方案」。先看预览，再决定是否应用。「Skill 与 MCP」提供可复制的 Skill 和本地只读服务配置。

<p align="center">
  <a href="docs/icon-studio.md#中文"><img src="docs/images/badges/studio-cn.svg" alt="图标工坊" height="32"></a>
  <a href="skills/mbar-icon-studio/SKILL.zh-Hans.md"><img src="docs/images/badges/skill.svg" alt="Skill" height="32"></a>
  <a href="docs/icon-studio.md#mcp"><img src="docs/images/badges/mcp.svg" alt="MCP" height="32"></a>
  <a href="skills/mbar-icon-studio/examples"><img src="docs/images/badges/examples.svg" alt="JSON × 6" height="32"></a>
</p>

### 两排图标，分别调节或统一调整

| 下拉栏 → 项目间距 → 下拉栏与菜单栏… | 外观（⌘3） |
| --- | --- |
| ![下拉栏与菜单栏的两个滑块和图标间距预览](docs/images/084-zh-spacing.png) | ![对照浅色和深色背景下的下拉栏配色](docs/images/084-zh-appearance.png) |

「分别调整」提供两个滑块，「统一调整」共用一个数值，范围都是 0–24 点。应用后下拉栏立即生效。菜单栏间距需单独确认，支持这项设置的第三方应用下次启动时生效。MBAR 不会替你退出其他应用。Wi‑Fi、时钟等系统项目仍由 macOS 控制。点「恢复菜单栏原间距…」可以还原首次修改前的设置。

「下拉栏」可以选择图标条、网格或列表。「外观」可以调整背景、渐变、透明度、边框和图标颜色。想让整排图标同色，试试「统一黑白」。想保留彩色指示灯，试试「静透」。只想改一个应用，选「图标… → 单独设置…」。

<details>
<summary><strong>键盘操作、排序与重新授权</strong></summary>

- 用 Tab 或 Shift-Tab 进入下拉栏，方向键移动，回车或空格打开，Esc 收起。右键可触发原应用支持的次要操作。锁定后下拉栏会保持展开。
- 「下拉栏 → 排序…」可以按名称排列、跟随系统或保存自定顺序。「系统菜单栏 → 应用到系统…」需另行确认，只调整符合条件的系统位置。需要回退时选「恢复上次位置…」。
- 更新后明明已打开开关却仍提示未授权，可以右键点 MBAR →「重新授权辅助功能…」。确认后会清除当前用户下所有同标识 MBAR 副本的辅助功能记录。重新允许 MBAR，再按需启用隐藏。屏幕录制权限和图标选择会保留。

</details>

### 校验下载文件

在下载目录运行对应命令，对照上方 **SHA-256** 文件中同名文件的校验值。

```sh
shasum -a 256 MBAR-0.8.7-macos-arm64.dmg
shasum -a 256 MBAR-0.8.7-macos-arm64.zip
```

<details>
<summary><strong>隐私、本机数据和卸载</strong></summary>

实时帧仅在下拉栏打开时留在内存，MBAR 不采集音频。关键词匹配和可选的 Apple 设备端模型在本机运行。复制的提示词包含描述和当前图标方案，交给外部助手前请检查内容。

| 位置 | 内容 |
| --- | --- |
| UserDefaults 中的 `local.qiushan.MBAR` | 语言、分类、预设、图标库、已应用方案和诊断 |
| `~/Library/Application Support/MBAR/` | `IconMappings.json`、`ImportedIcons/`、`MenuBarUndo.plist` 和 `MenuSpacingUndo.plist` |

移除应用后，系统偏好仍会保留。如需还原系统间距和位置，请先在 MBAR 中恢复，再显示全部图标、退出并移除应用。降级前建议备份以上两处数据。

</details>

### 源码构建

<details>
<summary><strong>使用 Xcode、macOS 27 SDK 和 Swift 6.4 构建发行版</strong></summary>

```sh
git clone https://github.com/QiushanHuang/MBAR.git
cd MBAR
git switch --detach v0.8.7
swift test
swift test -c release
./scripts/build-app.sh
./dist/MBAR.app/Contents/MacOS/MBAR --diagnostics
```

脚本生成 `dist/MBAR.app`，不会自动安装。分享带 `--items` 的诊断前，请隐去应用标识和坐标。

</details>

<p align="center">
  <a href="#源码构建"><img src="docs/images/badges/build-cn.svg" alt="源码构建" height="32"></a>
  <a href="CHANGELOG.md#中文"><img src="docs/images/badges/changelog-cn.svg" alt="更新记录" height="32"></a>
  <a href="https://github.com/QiushanHuang/MBAR/issues"><img src="docs/images/badges/issues-cn.svg" alt="反馈问题" height="32"></a>
  <a href="CONTRIBUTING.md#中文"><img src="docs/images/badges/contribute-cn.svg" alt="参与贡献" height="32"></a>
  <a href="LICENSE"><img src="docs/images/badges/license.svg" alt="GPL-3.0" height="32"></a>
</p>

由 [Qiushan](https://github.com/QiushanHuang) 和[贡献者](CONTRIBUTORS.md)共同维护 · [第三方声明](THIRD_PARTY_NOTICES.md)
