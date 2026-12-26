# Changelog

## [0.8.7](docs/releases/v0.8.7.md#english) — 2026-12-26

Build 36 · Restart after granting Screen Recording access.

- Fixed the alert sound and blocked quit when macOS asked to reopen MBAR with the icon or batch sheet still open.
- **Restart MBAR** now launches a single replacement after the quit request reaches the app delegate. The replacement waits for the previous process before reopening the icon settings. If the launch fails, MBAR stays open and displays the error.
- Unsaved previews and active edits remain protected. Save or discard changes before restarting.

## [0.8.6](docs/releases/v0.8.6.md#english) — 2026-12-26

Build 35 · A drag guide for Screen Recording access.

- When macOS denies an individual snapshot or batch fill, MBAR opens the relevant System Settings pane and a floating guide. Drag the running copy from either the guide or the original window.
- Open **Screen Recording Guide…** from the menu bar arrow at any time. A repeated denial keeps the retry controls available without reopening Settings repeatedly. Background refresh leaves the guide closed.
- The guide does not reset permissions, grant access or capture an image on its own.

## [0.8.5](docs/releases/v0.8.5.md#english) — 2026-12-26

Build 34 · One-click native snapshots for hidden icons.

- Individual reads temporarily reveal the chosen app even with Always Hide selected. They check permissions first, wait for a stable target and verify that hiding resumes. The category stays intact. Batch and live reads still exclude Always Hide.
- The capture can expand a recognized system overflow control and restore it afterward. A clipped or moving image gets a fresh sample. Single-item snapshots request just the target span.
- Show capture progress, cancellation and a distinct unsaved preview. Remove the blue focus ring on entry to the icon sheet, retaining Tab navigation and help.

## [0.8.4](docs/releases/v0.8.4.md#english) — 2026-12-26

Build 33 · English and Simplified Chinese throughout the app. Switch with the globe in Settings or the menu bar arrow. Saved names and recipe fields keep their original values.

- **Discovery and live icons.** ⌘R refreshes automatic artwork and queues a follow-up during a scan. Manual choices survive. Snapshot and live capture retry failed items on other displays with fresh identity and position checks. Eligible apps can opt into **Live on Open**.
- **Icon Studio.** Added a personal library, 18 built-in designs, eight editable AI briefs, a drawing canvas with per-state accents and undo, a sixth example and a Chinese edition of the copyable Skill. Existing recipes still load.
- **Spacing.** Separate or link the shelf and menu bar from 0 to 24 pt. Applying system preferences requires confirmation. Restore recovers the original pair. Compatible apps adopt the change at launch. System items keep their spacing.

[Guide](README.md#english) · [Icon Studio](docs/icon-studio.md#english) · [Release notes](docs/releases/v0.8.4.md#english)

## [0.8.3](docs/releases/v0.8.3.md#english) — 2026-12-26

Build 32 combines Icon Studio with the permission assistant and settings refinements from local builds 30 and 31.

- Design per-app icon pairs with original vectors, saved images or system symbols. Preview light and dark backgrounds, fill changes and motion. Choose hover, press, a local toggle or the dedicated KeepingYouAwake adapter.
- Generate recipes with an available on-device Apple model, match local keywords or import an assistant's JSON. Added a reusable Skill, five examples and an optional read-only stdio MCP server.
- Drag the running app into System Settings from a floating guide. A separate confirmation resets only MBAR's Accessibility entry for the current user.
- Removed stale toolbar focus after mouse navigation and corrected uneven outlines on layout cards.

[Icon Studio guide](docs/icon-studio.md#english) · [Release notes](docs/releases/v0.8.3.md)

## [0.8.1](docs/releases/v0.8.1.md#english) — 2026-12-26

Build 29 · First public release since [0.7.7](docs/releases/v0.7.7.md). Includes the changes in the two development builds below.

### Added

- Search apps by name or bundle ID, filter by visibility and use ⌘1–3 to navigate Settings. Choose compact, standard or roomy spacing.
- Preview the same shelf on light and dark backgrounds. Choose from 12 presets, solid fills and gradients, custom colors, independent background and icon opacity, outlines and corner shapes.
- Override color, size and opacity per app. These choices survive preset changes without replacing the source image.
- Arrange shelf items by dragging, save an order snapshot or follow macOS. Applying a system layout requires confirmation and backs up affected positions.
- Fill missing icons individually or in a batch. Batch capture saves each successful crop. Live refresh can show recognized status values exposed through Accessibility.

### Fixed

- Corrected the size-dependent fading of focused glass icons and labels. Quiet Glass now shares one adaptive foreground across the shelf by default. Original artwork and partial status indicators retain their detail.
- Restored click targets on fully transparent tinted glass. The appearance preview now respects the latest icon selection even after the shelf closes.
- Removed idle click monitors and redundant updates, reused unchanged bitmaps and avoided polling when no item can provide a live image or value.

[Upgrade notes, controls and validation](docs/releases/v0.8.1.md) · [Compare with v0.7.7](https://github.com/QiushanHuang/MBAR/compare/v0.7.7...v0.8.1)

## 0.8.0 (development build 28)

- Follow the system menu bar or arrange the shelf by dragging. Save a shelf snapshot and restore it later. The separate system layout editor backs up the affected positions before applying a confirmed change and checks for conflicts.
- Capture a single collected icon on demand or select missing icons for sequential capture. MBAR temporarily shows only the selected app and restores hiding before saving. Supported status items can show live CPU, memory, battery or transfer rate text when native refresh is enabled.

## 0.7.8 (development build 27)

- Quiet Glass now chooses one foreground color per icon or label and softens text showing through the shelf. The appearance editor previews light and dark pages and lets you switch off the extra contrast. Existing custom presets keep their settings.
- Choose how long a temporarily revealed icon stays visible after its native menu closes. With native refresh enabled and the shelf still open, MBAR tries to refresh that icon before it disappears. The snapshot lasts only for the current shelf session.

## 0.7.7 — 2026-11-27

- The **静透** preset uses the original clear glass in its Settings-focused appearance, including its color transmission and refractive rim. Unlocking the shelf keeps that appearance. All materials share the same outer corners across shelf layouts.

- Choose fixed black, fixed white, system appearance or background-adaptive ink for clear-glass symbols and labels.

- Clear-glass shelf icons and labels share a single glass surface. Automatic foreground ink chooses one color per glyph or label from its background and retains the alpha of fine artwork. Light and dark foreground overrides replace the previous icon backings. Original-color icons keep their artwork.

## 0.7.2 — 2026-11-20

- Clear-glass shelf icons draw the source alpha once, keeping narrow openings and multi-level status indicators visible. Local contrast backgrounds support automatic, light and dark ink treatments in the appearance editor.

## 0.7.1 — 2026-11-20

- Resize shelf app icons from 70% to 150%. At 100%, captured artwork uses its measured point dimensions; artwork without a known native size uses a proportional menu-sized fallback.
- Place the lock and Settings controls on the left or right. The strip, grid and list reserve space for the artwork and keep the controls accessible as items scroll.
- Improved contrast for monochrome and full-color icons on Apple clear glass, including artwork with both light and dark details.

## 0.7.0 — 2026-11-20

- Choose a compact strip, labeled grid or list. Dock the shelf at either side of the display or expand it left, right or centered under its menu-bar entry. Arrow keys navigate items and scroll them into view.
- Choose from seven appearance presets or save your own. **桌面水晶** (Desktop Crystal) combines 35% frosting with 0% tint and native glass refraction at the edges. Frosting, tint and translucent background opacity can be adjusted independently where applicable.
- Optionally refresh visible native icons while the shelf is open. Manual artwork takes priority, and Clash Verge Rev speed text can update when exposed through Accessibility.
- Fixed off-screen placement when the menu-bar entry overflows and icons shifting to the lower left when switching glass materials.

[0.7.0 release notes, upgrade and test details](docs/releases/v0.7.0.md)

## 0.6.0 - 2026-10-28

### Changed

- Reorganized Settings around the app list, clearer visibility choices, a resizable window and contextual help. Permission, error and recovery actions remain visible when needed.
- Simplified icon selection and previews. Rescanning preserves an unsaved choice; closing, undoing or resetting warns before discarding it.
- Added visible keyboard focus and Tab/Shift-Tab navigation across shelf items and controls. Hiding can still be switched off after its last selected app is changed to visible.
- Reconcile menu-bar visibility after startup, wake, display changes and MenuBarAgent replacement; host identity and transition generations prevent stale native work from being treated as current.

Debug and Release each passed 79 tests; one opt-in live capture test was skipped. See [0.6.0 notes](docs/releases/v0.6.0.md) for upgrade details and limits.

## 0.5.0 - 2026-09-26

### Added

- Automatic discovery across app images, compiled `Assets.car` catalogs and Electron ASAR archives, alongside existing verified adapters.
- Per-app icon selection with light/dark previews, original/template rendering, custom PNG/TIFF/JPEG import, recovery to automatic matching and persistent one-step undo.
- User-confirmed native snapshots of currently visible menu icons. Captures carry a timestamp and are invalidated when the target app version changes.
- Bounded background scanning, priority for the app being configured, and finite retries for menu items that appear after application launch.

### Fixed

- Compound names such as `statusicon` and `menubarpinyin` were skipped. Menu-related candidates are now ranked before using the decode budget.
- An outdated negative screen-capture preflight could stop a valid capture request. ScreenCaptureKit now handles actual access for explicit user requests.
- Capture permission failures now offer System Settings, retry and restart actions. Restarting returns to the same icon settings.
- Late discovery results cannot overwrite a newer selection or repopulate an exited application. Changed resource files require revalidation.
- DMG packaging uses macOS 27's `diskutil image create from` command; the deprecated creation path returned `Resource busy` on the release host.

### Behavior and limits

- Only a unique high-confidence candidate is adopted automatically. Ambiguous or incomplete scans remain a user choice.
- Native capture does not reveal hidden items. Empty, faded, clipped or moving targets are rejected.
- All saved images are static, including battery percentages and speed labels. Multiple-item mapping and live status mirroring remain unsupported.
- Resource discovery needs no Screen Recording permission. Optional native capture does; no audio is recorded.

Debug and Release each pass 67 automated tests; one additional live-capture test is skipped unless explicitly requested and was run separately. Installed-app GUI checks confirmed native previews for WeChat and AlDente. See [v0.5.0 notes](docs/releases/v0.5.0.md) for validation and upgrade details.

## 0.4.0 — 2026-09-20

First public GitHub distribution of MBAR for macOS 27 on Apple Silicon.

- Compact single-row shelf with original menu-icon resource adapters.
- Per-app Visible, Auto-hide and Always-hide categories.
- Left/right interaction forwarding and an optional shelf lock.
- Show-all recovery, persistent category preferences and experimental native hiding.
- Teal menu-bar/shelf identity shared by the app icon and documentation.
- English and Simplified Chinese documentation in one README, installation guide,
  contributor attribution, source build instructions, DMG/ZIP packaging and SHA-256 checksums.
- Diagnostic version now follows the application bundle metadata.

This is an ad-hoc-signed, unnotarized early release. Private API hiding, static
artwork, limited adapters and physical-display compatibility limits are documented
in the README. Local prototype versions before 0.4.0 were not GitHub releases.

## 中文

### [0.8.7](docs/releases/v0.8.7.md#中文) — 2026-12-26

构建 36 · 修复录屏授权后重启失败。

- 修复图标设置或批量补全窗口阻止系统退出，导致点「退出并重新打开」时响提示音却没有重启的问题。
- 应用内「重启 MBAR」在系统将退出请求交给应用后才启动接替进程。新进程等旧进程退出，再返回原图标页。启动失败时保留当前窗口并说明原因。
- 未保存的预览和正在进行的编辑继续受保护。请先保存或放弃本次修改再重启。

### [0.8.6](docs/releases/v0.8.6.md#中文) — 2026-12-26

构建 35 · 录屏授权拖放向导。

- 手动读取或批量补全被 macOS 拒绝录屏时，自动打开对应的系统设置页和悬浮向导。可从向导或原窗口拖入正在运行的 MBAR。
- 右键点箭头即可打开「录屏授权向导…」。重复被拒时保留重试入口，不反复打开设置。后台刷新不会自动弹窗。
- 浮窗不重置权限、不代为授权，也不会自行触发截图。

### [0.8.5](docs/releases/v0.8.5.md#中文) — 2026-12-26

构建 34 · 一键读取隐藏图标。

- 手动读取时可以临时显示指定的「始终隐藏」或「收入下拉栏」应用。先检查权限，定位后截取，恢复后核实图标已收起。分类不变，批量补全与实时刷新仍跳过「始终隐藏」。
- 必要时尝试展开系统菜单栏的折叠区，结束后只收起本次展开的部分。图像裁切异常或位置变化时再次取样，单项快照缩小到目标所在的范围。
- 增加读取进度、取消和未保存提示。修复打开图标窗口时自动出现的蓝色焦点框，保留键盘导航和说明按钮。

### [0.8.4](docs/releases/v0.8.4.md#中文) — 2026-12-26

构建 33 · 应用内支持简体中文和英文，可在设置底部或菜单栏右键菜单中切换。自定义名称和图标方案字段保持原值。

- **识别与实时图标。** ⌘R 重新扫描自动匹配的资源。连续刷新会安排下一轮，保留手动选择。快照和实时读取可跨屏重试，每块屏幕独立检查图标身份与位置。符合条件的项目可以单独启用「打开时显示并刷新」。
- **图标工坊。** 增加个人图标库、18 个交互预设、8 种可填写的提示词模板、带撤销和分状态点缀的绘图画布、第 6 个示例与可复制的中文 Skill。兼容旧方案。
- **图标间距。** 下拉栏与菜单栏可分开调整或联动，范围为 0–24 点。写入系统设置前需单独确认，支持还原原有的两项偏好。兼容应用重新打开后生效，系统项目保留原有间距。

[使用指南](README.md#中文) · [图标工坊](docs/icon-studio.md#中文) · [更新说明](docs/releases/v0.8.4.md#中文)

### [0.8.3](docs/releases/v0.8.3.md#中文) — 2026-12-26

构建 32 新增图标工坊，并合入本地构建 30、31 的授权向导和界面修复。

- 原图、系统符号和自绘矢量可按应用组合成双状态图标。支持深浅预览、悬停、按下、本地切换及 KeepingYouAwake 防休眠适配。
- 支持可用的 Apple 设备端模型、内置关键词匹配和外部 AI 方案导入。附带 Skill、五套示例和可选的本地只读 MCP 服务。
- 授权向导提供正在运行的应用图标，可直接拖入系统设置。重新授权需确认，只重置当前用户的 MBAR 辅助功能记录。
- 修复鼠标切页后残留的工具栏焦点框和排列卡片描边不均。

[图标工坊指南](docs/icon-studio.md#中文) · [更新说明](docs/releases/v0.8.3.md)

### [0.8.1](docs/releases/v0.8.1.md#中文) — 2026-12-26

构建 29 是继 [0.7.7](docs/releases/v0.7.7.md) 之后的首个公开版本，包含下方两个开发构建的改动。

#### 新增

- 在设置中按应用名或标识符搜索，按显示方式筛选，用 ⌘1–3 切换页面。下拉栏间距有紧凑、标准、宽松三档。
- 同时预览同一组图标在深浅背景上的效果。提供 12 款预设，支持纯色、渐变、自选颜色、独立的图标与背景不透明度、边框和圆角。
- 可为单个应用单独设置配色、大小和不透明度。切换预设后仍生效，原图保持不变。
- 支持拖动排序、保存下拉栏顺序快照和跟随系统顺序。改动系统图标位置需单独确认，写入前自动备份。
- 支持单项读取与批量补全。批量模式逐项保存可用快照。实时刷新可显示应用通过辅助功能提供的状态值。

#### 修复

- 修复玻璃下拉栏获得焦点后图标随尺寸变灰的问题。「静透」默认整栏统一取色，保留原彩图标及半透明状态点。
- 修复全透明着色玻璃的点击穿透。关闭下拉栏后更换图标，外观预览现在会显示最新选择。
- 移除空闲时的点击监听，复用未变化的位图，没有可刷新项目时停止轮询。

[升级、操作与验证](docs/releases/v0.8.1.md) · [与 v0.7.7 对比](https://github.com/QiushanHuang/MBAR/compare/v0.7.7...v0.8.1)

### 0.8.0（开发构建 28）

- 下拉栏支持按名称、跟随系统或自定义顺序，可拖动排序、保存和恢复快照。系统菜单栏单独编辑，确认后才更新偏好位置，写入前自动备份并检查冲突。
- 支持按需临时显示并读取单个收纳图标，也可以勾选缺失图标逐个补全。开启原生刷新后，支持从应用公开的辅助功能标题中读取明确标注的 CPU、内存、电量和网速。

### 0.7.8（开发构建 27）

- 「静透」预设默认按整枚图标或整段文字选择黑白前景，并弱化透过玻璃的网页文字。外观编辑器新增浅色和深色预览，可关闭「增强可读性」。已保存的自定义预设沿用原设置。
- 可设置原生菜单关闭后等待多久再隐藏临时显示的图标。开启「刷新可见的原生图标」且下拉栏仍打开时，MBAR 会尝试在图标隐藏前更新一次，关闭下拉栏后释放快照。

### 0.7.7 — 2026-11-27

- 「静透玻璃」直接使用原玻璃在设置窗口获得焦点时的材质，解锁后保留相同的透色、磨砂和边缘折射。所有下拉栏材质、布局和外观预览共用同一套外圆角。

- 玻璃前景颜色可选固定黑色、固定白色、跟随系统外观或随背景。

- 苹果液态玻璃上的图标和文字直接显示在同一片玻璃上。每枚图标、每段文字分别按整体背景明暗选色，跨越边界时笔画保持同色，保留细线、镂空与状态读数；也可手选浅色或深色前景。旧的衬底偏好会沿用对应的笔画颜色。

### 0.7.2 — 2026-11-20

- 修正苹果液态玻璃上细线、镂空与半透明图案糊成一团的问题。外观设置中的「图标显示」可以切换自动、浅底深色或深底浅色。

### 0.7.1 — 2026-11-20

- 在设置中将下拉栏应用图标调至 70%–150%，一键恢复 100%。原生快照按实测点尺寸显示，缺少原生尺寸的素材按比例适配。
- 锁定和设置按钮可以一起靠左或靠右；图标放大时，下拉栏会为它们预留空间。
- 改进苹果液态玻璃上单色、双色和彩色图标的对比度。

### 0.7.0 — 2026-11-20

- 新增网格和列表布局，可贴屏幕两侧停靠，或在菜单栏入口下方向左、居中、向右展开。方向键可移动焦点并滚动到相应项目。
- 新增七款外观预设，可保存个人预设。「桌面水晶」默认磨砂 35%、着色 0%，圆角边缘保留原生折射。苹果液态玻璃可单独调磨砂，半透明材质可调背景不透明度。
- 可在下拉栏打开期间刷新可见的原生图标，手选图标优先。Clash Verge Rev 提供辅助功能网速文字时可更新读数。
- 修复入口处于菜单栏溢出区时的窗口定位，以及切换玻璃材质后图标偏向左下的问题。

[0.7.0 更新说明、升级与验证](docs/releases/v0.7.0.md#中文)

### 0.6.0 — 2026-10-28

- 设置页以应用列表为中心，显示方式更直接，窗口可调整大小，次要说明按需查看；保留必要的授权、错误和恢复入口。
- 简化图标预览与选择。重新扫描保留未保存的选择；关闭、撤销或恢复自动匹配前会提示可能丢失的内容。
- 下拉栏增加可见键盘焦点及 Tab / Shift-Tab 导航；最后一个隐藏应用改为常驻后仍可关闭隐藏。
- 调整启动、唤醒、显示器变化和系统菜单栏进程更替时的恢复过程，以进程身份与状态代次隔离过期操作。

Debug 和 Release 各有 79 项测试通过、1 项实机采集测试跳过；升级说明和限制详见 [0.6.0 更新说明](docs/releases/v0.6.0.md#中文)。

### 0.5.0 - 2026-09-26

#### 新增

- 在现有专用适配之外，自动搜索普通应用图片、`Assets.car` 图像资源库和 Electron ASAR 归档。
- 每应用图标选择：明暗预览、原色/模板显示、自定义 PNG/TIFF/JPEG 导入、恢复自动匹配和持久单步撤销。
- 读取当前可见原生图标，预览确认后保存快照；记录采集时间，目标应用版本变化后要求重新采集。
- 有界后台扫描，优先处理正在配置的应用，并对启动后延迟出现的菜单项目做有限重试。

#### 修复

- 补齐 `statusicon`、`menubarpinyin` 等连写名称，先排序再解码，减少弱候选耗尽名额的情况。
- 旧录屏预检值为否时会直接阻断取图；现在由 ScreenCaptureKit 处理用户主动请求的实际授权。
- 权限失败时提供系统设置、重试和重启入口；重启后返回原图标设置。
- 旧扫描结果不能覆盖新选择或恢复已退出应用；资源变化后重新校验。
- DMG 打包改用 macOS 27 的 `diskutil image create from`；旧创建命令在发行环境报 `Resource busy`。

#### 行为与限制

- 只有唯一高可信候选自动采用；有歧义或扫描不完整时由用户选择。
- 原生采集不会主动展开隐藏项目，空白、淡化、裁切不完整或位置变化的图像会被拒绝。
- 保存内容均为静态图片，包括电量和网速文字；暂不支持多项目逐个映射或实时状态镜像。
- 资源发现无需录屏权限；可选原生采集需要，不录制音频。

Debug 和 Release 各有 67 项自动测试通过；另一个实机采集测试默认跳过，已显式单独运行。安装版 GUI 已确认微信和 AlDente 的原生预览成功。验证与升级说明见 [v0.5.0](docs/releases/v0.5.0.md#中文)。

### 0.4.0 — 2026-09-20

首次 GitHub 公开发行，面向 macOS 27 / Apple Silicon。

- 单行下拉栏与原始菜单图标资源适配。
- 常驻、自动隐藏、总是隐藏三种分类。
- 左右键转发、可选锁定按钮、显示全部恢复与分类保存。
- 统一应用与文档 Logo，同页中英文 README、安装操作说明与贡献署名。
- DMG / ZIP 打包、SHA-256 校验，诊断版本改为读取应用包元数据。

发行包为 ad-hoc 签名、未经 Apple 公证的早期版本。
私有隐藏接口、静态图标、适配范围及实机兼容边界见 README。
0.4.0 之前的本地原型并非 GitHub 发行版。
