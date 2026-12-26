# Icon sources and live readings · 图标提取方法与边界

[English](#english) · [中文](#中文) · [README](../README.md)

## English

MBAR discovers accessibility items, then resolves their artwork separately. On macOS 27, a readable button can still have no pixels of its own while hidden. The shelf uses manual choices, known adapters, ranked local resources and optional native captures. It does not execute other apps’ code or pass off a generic application logo as the menu icon.

- **Restart after access changes.** With the icon picker or batch window open, you can use the system’s **Quit & Reopen**. **Restart MBAR** in the icon window asks AppKit to quit and starts one replacement after the quit request reaches the app. The new copy waits for the previous process to exit, then returns to the selected app’s icon. Save or discard pending edits before restarting.
- **Recording access.** An actual ScreenCaptureKit denial during a manual request opens System Settings and a draggable guide once. Drag the running MBAR app from the floating panel or the original sheet. You can reopen it with **Screen Recording Guide…** in the menu bar. A negative preflight alone never blocks capture. A cancelled operation, an ordinary error or a passive refresh cannot trigger this guide.
- **One-time capture.** In **Icon…**, click **Capture Native Icon** or **Reveal and Capture**. MBAR checks capture access before temporarily allowing the selected app. This includes an app set to Always Hide only when you request it individually. If the item is still absent, MBAR looks for a system overflow control and closes only the expansion it initiated. Check the preview before clicking **Use Snapshot**. Batch fill and Live on Open continue to exclude Always Hide.
- **Refresh.** In Menu Bar Apps, ⌘R requests fresh discovery and a new lookup for automatic matches. Another request during a scan queues a follow-up pass. Ambiguous candidates require a choice. Manually assigned images are preserved.
- **Visible items.** Native snapshots and live refresh try the active display first, then retry missing items on other displays. Each display needs its own matching process, Accessibility element and rectangle before and after capture. A faded or obstructed crop may fail. A rejected crop from one display cannot overwrite a successful one.
- **Hidden items.** Passive refresh leaves visibility unchanged. Opt into **Live on Open** for an eligible single-item app to let it appear in the menu bar while the shelf is open. This requires Screen Recording for native pixels. Closing the shelf or losing authorization ends that temporary visibility. Always-hidden apps are excluded.
- **No live pixels.** Some apps expose a current percentage or transfer rate through Accessibility. Others need a saved icon or a design from [Icon Studio](icon-studio.md#english). A static snapshot alone cannot track app state.

## 中文

### 0.8.7 的授权后重启

图标设置或批量补全窗口打开时，系统的「退出并重新打开」可以正常执行。使用窗口里的「重启 MBAR」时，只有系统把退出请求交给应用后，MBAR 才启动接替进程。新进程等待旧进程退出，再返回原图标页。未保存的图标预览仍受保护，重启前请先保存或放弃。

### 0.8.6 的录屏授权向导

手动读取或批量补全被 ScreenCaptureKit 明确拒绝时，MBAR 会打开「系统设置 → 隐私与安全 → 录屏与系统录音」和悬浮向导。拖动卡片即可把正在运行的 MBAR 交给系统设置。列表不接受拖放时，点「＋」后拖进文件选择窗口。授权完成后回到原窗口重试。也可以从右键菜单的「录屏授权向导…」手动打开。

同一窗口连续重试不会重复弹出。仅预检显示未授权、普通错误、取消操作及被动刷新均不会触发自动向导。系统授权由用户确认，向导不会重置录屏记录。

### 0.8.5 的单项原生快照

用户明确点名读取某个应用时，MBAR 先检查权限，再临时显示这个应用。原来选择「始终隐藏」也可以读取，无需更改分类。原生图标仍未出现时，MBAR 会尝试展开系统折叠区，只收起本次操作展开的部分。读取过程中可取消。系统确认恢复隐藏后，MBAR 还会检查图标是否已从屏幕收起。预览需点「使用原生快照」才会保存。

「始终隐藏」仍然不参加批量补全、后台刷新或「打开时显示并刷新」。如果原应用关闭了菜单栏图标，或 macOS 未允许它出现在菜单栏，请先打开原应用的图标开关，并检查「系统设置 → 菜单栏」。

### 0.8.4 的重扫与多屏读取

- 在「菜单栏应用」按 ⌘R 会重新发现应用并重查自动匹配的图标资源。扫描中再次刷新会排入下一轮。保留手动选择，候选有歧义时由用户决定。
- 单项快照和实时读取优先尝试活跃屏幕，只将未读到的项目交给其他显示器重试。每块屏幕分别核验进程、辅助功能元素和位置，避免沿用另一块屏幕的坐标。
- 常规刷新保持原有显隐状态。对符合条件的单项应用，可在「收入下拉栏」后单独确认「打开时显示并刷新」。展开时该项也会暂时出现在原生菜单栏，收起或拒绝屏幕录制后恢复。手选图标、自定义图片、独立工坊图形优先。「始终隐藏」不参与。
- 一次 macOS 27.0.1 四屏测试中，非活跃菜单栏淡化导致主屏 4 个可见样本全部未通过图像质量检查。按屏重试后，连续两轮均接受 4 项，其中 1 项在两秒后读到变化。样本限于当时可见的图标，无法推断所有应用的识别率。

MBAR 优先使用本地资源或用户选择的图片。原生快照与实时图像刷新需要屏幕录制权限。静态资源与单项快照从 0.5.0 起提供，定期刷新从 0.7.0 起提供。

### 0.8.3 的图形和状态

图标工坊保留原有的来源记录。方案可以引用原图，也可以用符号或路径独立绘制。完全使用新图形时，MBAR 不再为这项图像做原生轮询。KeepingYouAwake 可以通过专门的只读适配判断开关。通用的本地切换只记录转发操作，不能推断目标应用的内部状态。[工坊与信号说明](icon-studio.md#中文)

## 从 0.8.1 起的三种读取方式

- **单项读取**。菜单栏中已可见的图标可直接预览。启用隐藏后，已收纳的单项可用「临时显示并读取」。MBAR 只在这次操作期间临时显示目标应用，读完恢复隐藏，用户确认后才保存。
- **批量补全**。「补全图标…」默认勾选符合条件且没有手动覆盖的缺失项。核对列表后点「读取并保存」，每项独立读取，自动保存合格快照。停止时保留已保存项。「始终隐藏」和多项目应用不会进入补全列表。
- **被动刷新**。下拉栏打开且启用「刷新可见的原生图标」时，MBAR 在每块显示器上按目标图标的横向范围合并采样。除单独确认「打开时显示并刷新」的应用，常规刷新不会主动显示隐藏项目。原生菜单关闭时，若下拉栏仍开着，会尝试在图标重新隐藏前保存本次会话的最后一帧。收起后清空。

## macOS 27 上哪些图标能更新

2026 年 11 月 20 日，本机 macOS 27.0.1 使用下拉栏的刷新服务连续采样。在同一轮中，LemonMonitor 的三次采样得到三幅不同图像，MBAR 箭头的三次采样得到同一幅图像。关闭采样会清空内存中的图像。这个测试使用两个原本就在主屏可见的项目。

| 情况 | 下拉栏采用的方法 |
| --- | --- |
| 项目在当前显示器上可见，应用只有一个菜单项目，位置可确认 | 默认关闭的「刷新可见的原生图标」开启后，使用 ScreenCaptureKit 批量读取菜单栏；比对采集前两次及采集后的位置和身份，再逐项检查裁切质量。成功时每轮结束后约两秒再采样。 |
| 原生图标隐藏，但应用主动提供状态值 | MBAR 可识别辅助功能标题中明确标注的 CPU、GPU、内存、电量百分比或传输速度。Clash Verge Rev 另有专用网速适配。仅解析标题无需录屏，读数取决于应用提供的内容。 |
| 原生项目持续隐藏且未提供动态内容 | 继续使用已配置的静态来源。缺少图标时可从下拉栏点击该项进行配置。手选资源及自定义图片始终优先。 |

AppKit 的 `NSStatusItem.button` 从应用持有的状态项目访问按钮。此次在 Apple 文档及下列实现中，未找到通用的跨进程接口，可以直接得到另一应用持续隐藏项目的实时图像。ScreenCaptureKit 允许包含菜单栏画面，读取到的内容取决于系统实际绘制的项目。[Apple NSStatusItem.button](https://developer.apple.com/documentation/appkit/nsstatusitem/button) · [Apple SCContentFilter.includeMenuBar](https://developer.apple.com/documentation/screencapturekit/sccontentfilter/includemenubar)

Thaw 在项目临时可见时取得图像，并处理打开菜单造成的高亮。baaar 会临时显示一批隐藏项目并截图缓存。MBAR 的被动刷新保持原有显示方式。手动发起的单项读取和批量补全可以临时显示收纳项。[Thaw 缓存逻辑](https://github.com/thaw-app/Thaw/blob/8b34c731f9abb02dd0f9092e14327178d30f5e6a/Thaw/Items/Capture/ConcealedCapturePersistence.swift) · [baaar 的实现说明](https://github.com/bylaaabs/baaar/blob/fcecf22d75a5fd88963c3cb3fc71a5d2a852cd7f/README.md#how-it-works) · [Clash 网速标题实现](https://github.com/clash-verge-rev/clash-verge-rev/blob/3f7af9ab022d04ebc45d96b56b58cd67e90fe90d/src-tauri/src/utils/tray_speed.rs)

可用 `MBAR_SHELF_PROBE_BUNDLES` 指定当前主屏上自然可见的应用，运行 `swift test --filter ShelfSamplingTests.testOpenShelfPollsVisibleItemsAndReleasesFramesOnClose`，检查成功轮数、不同图像数及关闭后的清理。

## 已实现的方法

| 方法 | 适用情况 | 处理方式 |
| --- | --- | --- |
| 普通图片资源 | PNG、TIFF、PDF、ICO | 根据名称、尺寸和透明度形成候选；菜单相关资源优先解码 |
| 编译后的 Assets.car | 原生 macOS 应用的图像、模板、矢量字形 | 用系统 assetutil 有界读取索引，用 AppKit 按名称取图；不执行目标应用代码 |
| Electron ASAR | 归档中的菜单图片 | 有界枚举并校验条目，优先处理 tray/status 等候选；不完整扫描不自动采用 |
| 已验证专用来源 | 已有资源路径、系统符号、校验过的内嵌图像 | 保留现有适配优先级；不通用猜测二进制内的图片身份 |
| 当前原生菜单栏快照 | 图标确实可见、位置稳定 | ScreenCaptureKit 只包含菜单栏，再裁切目标项目，预览后由用户保存 |

`statusicon`、`statusbar`、`trayicon`、`menubarpinyin` 等连写名称会被发现。
与应用同名的小尺寸透明图片也可作为手选候选；名称相同本身不足以自动采用。
强名称、模板属性和适宜尺寸可以支持自动匹配，竞争候选与状态/主题变体仍需确认。

Assets.car 的模板属性同时参考索引与 AppKit 实际返回的 `isTemplate`，覆盖矢量字形。
目录候选、归档候选和资源库候选先统一排序，再使用解码预算；不会由目录枚举先后决定优先级。
资源库索引进程有时间、输出大小和名称数量上限。系统缺少 assetutil 或其输出变化时，
该来源会明确报为不完整，其余来源继续可用。

## 使用当前原生图标

1. 保持目标应用运行，进入「菜单栏应用 → 图标…」，无需先修改分类。
2. 在可见项目上点「读取原生图标」，已收纳或始终隐藏的项目点「临时显示并读取」。
3. 检查深浅背景预览，选择保留原色或跟随下拉栏配色，再点「使用原生快照」。

此功能需要已有的辅助功能及屏幕录制权限。普通资源加载不需要录屏权限。
单项读取只豁免当前点名的应用，其他应用沿用原来的隐藏规则。
不可见、被遮挡、位置变化、疑似边缘裁切、空白或明显淡化的图像不会采用。
白色透明字形可转换为模板显示，彩色字形保留原色，用户也可在保存前调整。

保存的是静态图标及采集时间，不是实时图表或当前状态承诺。单项预览经确认后保存，批量读取按开始前勾选的范围自动保存有效裁切图，不保存整条菜单栏、桌面或其他窗口。应用版本变化后要求重新采集。
资源库映射还保存 Assets.car 文件摘要；资源库内容发生变化时要求重新确认，防止缓存旧图误用。

## 早期版本的实测与限制

同一批 20 个正在运行的菜单栏应用中，通用扫描找到至少一个候选的数量由 4 个增加到 15 个。
这是候选覆盖率，不是 15 个都自动匹配成功，也不代表候选都与当前原生状态一致。
新增覆盖包括微信、AlDente、Alfred、Bob、LaunchOS、LemonMonitor、讯飞输入法等。
已验证的专用适配独立保留。

在未展开系统栏的情况下，正式采集代码通过了 AlDente、Codex Pulse、LemonMonitor、微信
四个可见项目的测试。AlDente 保留彩色，另三项使用单色模板；隔离 GUI 也验证了
AlDente 原生电池图标的预览和保存。随后在实际安装版中复现并修复授权问题，
微信与 AlDente 的原生预览均成功。验证没有替用户保存新图标选择。

Command X、Creative Cloud 等应用没有在当前搜索范围内暴露合适的原始资源。
它们可在图标自然可见时使用原生快照。多个菜单项目尚未建立稳定的逐项目身份，仍拒绝自动映射。
v0.6.0 的动态图表可取静帧。隐藏状态下不能保证取得原生像素；本机 ScreenCaptureKit
未列出可单独截取的 MenuBarAgent 项目窗口，未采用旧系统的逐窗口抓取方式。
AX 接口用来核实身份和坐标，不将其当作通用图片数据接口。

## 调查资料

- [Apple：Bundle.image(forResource:)](https://developer.apple.com/documentation/foundation/bundle/image(forresource:))：按资源名读取 AppKit 图像与倍率表示。
- [Apple：SCContentFilter.includeMenuBar](https://developer.apple.com/documentation/screencapturekit/sccontentfilter/includemenubar)：菜单栏过滤；当前 SDK 明确空窗口包含列表不包含桌面和 Dock。
- [Apple：SCScreenshotManager](https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager)：单帧采集。
- [AssetCatalogTinkerer](https://github.com/insidegui/AssetCatalogTinkerer)：资源库枚举/导出的可行路径；本实现使用系统工具与 AppKit，没有引入其私有 CoreUI 接口。
- [Pelmet 图标缓存源码](https://github.com/fif7y/pelmet/blob/main/Pelmet/Editor/ItemImageCache.swift)：记录了共享菜单栏截图的淡化、刘海和位置映射问题；本实现因此保留拒绝条件和明确的静态快照标签。
- [Thaw macOS 27 跟踪](https://github.com/thaw-app/Thaw/issues/687)：新菜单栏架构的兼容性限制。

## 验证

运行 `swift test`、`swift test -c release` 以及 `scripts/build-app.sh`。
资源库测试使用仓库自制矩形素材，可由 `swift scripts/make-test-catalog.swift` 重建，
不分发第三方图标。实时采集测试默认跳过，显式设置 `MBAR_NATIVE_PROBE_BUNDLES` 后才运行；
它只读取指定的当前可见菜单图标，不操作折叠、分类或系统权限。

## 授权与底层接口补充

安装后若系统录屏开关已开启，旧进程的权限预检仍可能返回否。新版不再把
`CGPreflightScreenCaptureAccess` 的值当作用户请求的硬门槛，而让 ScreenCaptureKit
处理实际授权；拒绝时保留错误类型，提供录屏设置、重试和重启入口。只有用户主动取图
才调用该接口，普通资源发现不会请求录屏。重启后会返回原图标设置。

本机对 MenuBarClientCore / MenuBarClient 的只读检查发现了 `MBMenuBarItemContent.image`
与 `MBMenuBarItemImage.bitmapImage` / `symbolName`。这些是内容对象上的访问器；检查到的
ItemManager 接口负责提交和控制本应用的项目，未找到可供 MBAR 跨应用枚举并获取内容对象的入口。
21 个 AX 菜单项目没有暴露图像属性。上述范围不等于穷尽所有 Swift 私有接口，
但不能把发现内部图像类型直接当作可用的通用提取方案。

直接资源读取与原生画面采集是两条不同路径：静态图标可读 Assets.car/PNG 等资源；
电量数字、网速、波形可能只存在于运行中的绘制结果，没有独立图片文件。
SkyLight 的窗口抓取同样获取渲染像素，不是读取原始 NSImage；Thaw 记录的逐图标离屏窗口路径
主要针对 macOS 26，不能直接替代本机 macOS 27 的共享菜单栏。

参考：[Apple ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit)、
[Apple NSStatusBar](https://developer.apple.com/documentation/appkit/nsstatusbar)、
[Thaw 的权限和采集实现](https://github.com/thaw-app/Thaw/blob/development/Thaw/Utilities/ScreenCapture.swift)。
