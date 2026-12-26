# MBAR Icon Studio · 图标工坊

[English](#english) · [简体中文](#中文) · [Skill](../skills/mbar-icon-studio/SKILL.md) · [中文 Skill](../skills/mbar-icon-studio/SKILL.zh-Hans.md) · [MCP](#mcp) · [README](../README.md)

## English

Open **Menu Bar Apps → Icon… → Icon Studio…**. Save or cancel any pending source choice first. A recipe selects two drawings, a state rule, a motion and its trigger. It changes only the MBAR shelf. The original app still handles the menu.

### From a preset to your own icon

1. In **Icon Library**, hover over one of 18 presets to see its alternate state. Click a card to load it into the preview. Open **Design & Interaction** to set the weight, state, motion and period. Try **Fan** for hover rotation.
2. Click **Draw…** beside **Off** or **On**. The first stroke on **Base** replaces a symbol or the saved source. Use **Accents** to draw over it. Add a star, dot or freehand stroke, choose a color and click **Update Preview**. Undo and redo are local to the canvas. Each layer accepts up to 16 paths and 3,072 UTF-8 bytes.
3. Switch the preview between **Off** and **On**. Check the small and enlarged views on light and dark backgrounds. Enable **Shelf colors** to check a custom foreground.
4. **Save to Library…** creates a named copy in **My Icons**. Search it later, rename it or replace it with the preview. You can delete it without affecting an app that already has a copy. A reference to `source` uses the destination app’s saved image.
5. Click **Apply to Shelf**. To undo an applied design, return to **Icon… → Edit Recipe… → Restore Original…**. To share a portable design, use **Recipe → Export JSON…**.

| Choose a preset | Draw an accent |
| --- | --- |
| ![Preset library with a filled coffee cup in the preview](images/084-en-library.png) | ![An accent layer over a cup with two contrast previews](images/084-en-canvas.png) |

**What does “On” mean?** Hover and press respond to the pointer. **Local toggle** tracks successful primary actions for the current process and session. For KeepingYouAwake, choose **Sleep status**. MBAR checks the app’s own sleep-prevention helper and Accessibility hint while the shelf is open. Unknown or conflicting signals show a question mark. Reduce Motion stops movement while preserving the state change.

### Fill in a prompt

<p align="center"><img src="images/084-en-template.png" width="420" alt="The outline-to-fill prompt template with an editable subject, weight and tint"></p>

Choose **Create with AI → Fill In a Template…**. Pick outline-to-fill, spin, swing, pulse, a static design, a notification dot, custom vectors or an animation of the saved original. Edit the subject, weight and tint. Choose **Use This Brief** and refine the text.

> Draw a thin outline of a fan. Fill the blades on hover and rotate them once every three seconds. Keep the same center in both states.

- **Match Keywords** uses built-in rules. A template provides a starting point even without a model. **Generate on Mac** uses Apple’s on-device model when available.
- **Copy Prompt** includes the brief and current recipe. Review the text, give it to an assistant, then choose **Paste AI Recipe**. No screenshots or source image files are attached.
- **Skill & MCP → Copy Skill** copies the reusable instructions. **Copy MCP Configuration** points a client at the installed application. See [MCP](#mcp) below.

Six examples are ready in **Recipe → Load Example** and the [examples folder](../skills/mbar-icon-studio/examples). Try `wind` for a spin, `orbit` for a local toggle, `press-moon` for a press, `still-mountain` for a static drawing, `signal-dot` for an accent or `awake-cup` with KeepingYouAwake.

## 中文

工坊把图标拆成三个可以独立修改的部分。**图形**决定画什么，**状态**决定何时换图，**动效**决定怎样动。方案只作用于 MBAR 下拉栏，不替换目标应用的资源。

### 先存入图标库，再按需应用

1. 「图标库」里有 18 个预设。移入看另一种状态，点按载入预览。回到「图形与交互」调整线条、状态、动效和周期。
2. 在「关闭」或「开启」旁点「绘制…」。如果底图是系统符号或已保存的原图，在「底图」上落第一笔会替换原图。想保留它，切到「点缀」再画。可以手绘、加星星或圆点、调色、撤销和重做。每层最多 16 条路径、3,072 个 UTF-8 字节。
3. 点「更新预览」，在浅色和深色背景上检查小图标与放大图。打开「下拉栏配色」还能检查实际主题下的颜色。
4. 点「存入图标库…」为方案命名。「我的图标」里可以查找、改名、替换和删除，已应用给其他应用的副本不受影响。引用 `source` 的方案会使用目标应用自己的原图。
5. 选「应用到下拉栏」才会写入当前应用的设置。需要分享时用「方案 → 导出 JSON…」。

| 选择一个预设 | 在底图上加点缀 |
| --- | --- |
| ![咖啡杯与 18 个图标预设](images/084-zh-library.png) | ![在咖啡杯上叠加星星，预览两种背景](images/084-zh-canvas.png) |

### 从一只咖啡杯开始

在「菜单栏应用」中找到 KeepingYouAwake，点「图标… → 图标工坊…」。如果刚从候选中选了一张图，先保存或取消这次选择。已保存的图标可以用 `source` 引用。

1. 点「咖啡杯」使用系统符号，或选「方案 → 载入示例 → awake-cup」试用自绘版本。
2. 「状态」选「跟随防休眠」。在深浅预览下切换「关闭」和「开启」，检查杯子和蒸汽。这里只模拟外观，不会切换真实应用。
3. 选「轻跳 → 悬停时」，或把动效设为「无」。若需要开启时固定为黑色，勾选「开启」旁的「着色」并选黑色。深色桌面上建议让前景跟随预设，用填充区分状态。
4. 点「应用到下拉栏」。需要随时观察变化，可以锁定下拉栏。选「编辑工坊方案… → 恢复原图标…」回到先前的图标来源。

| 关闭和开启时的图形 | 编辑窗口 |
| --- | --- |
| ![左侧空杯，右侧实心杯，分别在浅色与深色上预览](images/awake-cup.png) | ![工坊中模拟开启状态](images/icon-studio.png) |

KeepingYouAwake 的[图标文档](https://github.com/newmarcel/KeepingYouAwake/blob/6907d6a2de19b788a96f50cca5232d87835a73c0/Documentation/Custom%20Icons.md)区分启用和停用图。它的[状态控制器](https://github.com/newmarcel/KeepingYouAwake/blob/6907d6a2de19b788a96f50cca5232d87835a73c0/Packages/KYAStatusItemUI/Sources/KYAStatusItemUI/KYAStatusItemController.m)用提示文字描述下一次点击的动作。例如“点按以允许进入睡眠模式”意味着当前正在阻止睡眠。

只有选用该适配并展开下拉栏时，MBAR 才按需检查 KeepingYouAwake 的辅助功能提示以及[它启动的 caffeinate 子进程](https://github.com/newmarcel/KeepingYouAwake/blob/6907d6a2de19b788a96f50cca5232d87835a73c0/Packages/KYASleepWakeTimer/Sources/KYASleepWakeTimer/KYASleepWakeTimer.m)。其他应用开启的防休眠任务不算。读数不明确或相互矛盾时显示问号。此判断针对特定应用，后续版本的实现变化可能影响结果。

### 写提示词

进入「AI 创作 → 填写模板…」，可以从填充、旋转、轻摇、呼吸、静态图标、通知圆点、自绘矢量、原图动画这 8 种模板起步。改好主体、线条粗细和颜色，再点「使用这条描述」继续编辑。「Skill 与 MCP」中可以直接复制 Skill 或 MCP 配置。

设备支持时，「本机 AI 生成」调用 Apple 的[设备端语言模型](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel)。「本地匹配」用内置关键词识别常见图形、颜色和动作，无需联网。需要更多原创图形时，可以点「复制提示词」，交给 Codex 等 AI，复制返回的 JSON，再点「粘贴 AI 方案」。

<p align="center"><img src="images/084-zh-template.png" width="420" alt="从空心到填充的提示词模板，可以调整主体、线条和颜色"></p>

**给原图添加交互**

> 沿用已保存的原图，保持原来的颜色。鼠标移入时缓慢旋转，一圈 3 秒，移出后回到静止状态。不要改变点击动作。

**为一组工具保持同一风格**

> 为显示器、咖啡杯、同步工具各写一份 MBAR JSON。使用 24 × 24 画布、2 个单位的留白与圆头线条。用同一组轮廓画出每个图标的关闭和开启状态。显示器保持静态，咖啡杯跟随 KeepingYouAwake，鼠标移到同步图标上时让它旋转。每个文件只放一个 JSON 对象。

**用气质和状态描述原创图标**

> 用山峰和太阳画一个安静的晨间图标。关闭时山峰空心，开启时填充，留出镂空的山谷。使用本地切换，开启时轻微呼吸，周期 2 秒。用 draw: 路径。不要使用文字或固定底色。

复制提示词会包含描述和当前方案，MBAR 不会附上你的图像或菜单栏截图。发给外部服务前请检查内容。「本地切换」仅记录 MBAR 本次运行中成功转发的左键操作，退出或更换目标进程后重置。菜单打开成功不代表某个系统功能真的启用。

### 六个可带走的例子

「方案 → 导出 JSON…」保存当前设计。「导入 JSON…」读回文件。恢复原图标前可先导出备份。系统开启「减少动态效果」时，图标仍可切换，动画会停用。

| 文件 | 行为 |
| --- | --- |
| [awake-cup.json](../skills/mbar-icon-studio/examples/awake-cup.json) | 自绘咖啡杯，跟随 KeepingYouAwake，悬停轻跳 |
| [wind.json](../skills/mbar-icon-studio/examples/wind.json) | 鼠标移入时填充并旋转的风扇 |
| [orbit.json](../skills/mbar-icon-studio/examples/orbit.json) | 由本地点击切换的镂空星标，开启时呼吸 |
| [press-moon.json](../skills/mbar-icon-studio/examples/press-moon.json) | 按下时出现星月并轻摇 |
| [still-mountain.json](../skills/mbar-icon-studio/examples/still-mountain.json) | 静态山峰与太阳，展示自绘路径 |
| [signal-dot.json](../skills/mbar-icon-studio/examples/signal-dot.json) | 仅在开启状态出现彩色通知点 |

## MCP

「AI 创作 → Skill 与 MCP → 在访达中显示 Skill」定位到随应用提供的[中文 Skill](../skills/mbar-icon-studio/SKILL.zh-Hans.md)。选择「复制 MCP 配置」可获取当前运行副本的准确路径。仅在你配置的客户端启动时提供标准输入输出服务，无需常驻进程、端口或 API 密钥。

Use **Create with AI → Skill & MCP → Copy MCP Configuration** to copy a configuration for the current installation. The optional stdio server reads bundled examples and recipe text. It cannot apply a recipe, grant permissions, inspect the live desktop or read an arbitrary image file.

```json
{
  "mcpServers": {
    "mbar-icons": {
      "command": "/Applications/MBAR.app/Contents/MacOS/MBAR",
      "args": ["--icon-mcp"]
    }
  }
}
```

For a TOML-based Codex configuration, the equivalent section is below. Merge it into the client’s existing settings only if desired.

```toml
[mcp_servers.mbar-icons]
command = "/Applications/MBAR.app/Contents/MacOS/MBAR"
args = ["--icon-mcp"]
```

| Tool | Arguments | Result |
| --- | --- | --- |
| `mbar_icon_example` | `name`, e.g. `wind` | JSON for one bundled example |
| `mbar_icon_prompt` | `brief`, optional `bundle` | A prompt with the drawing grammar and a starter recipe |
| `mbar_icon_preview` | `recipe` as a JSON string, optional `bundle` | Normalized JSON and a static PNG for both states on light and dark. Source references are previewed only in MBAR. |

Use `info.marcel-dierkes.KeepingYouAwake` as the bundle for `keepAwake`. Each recipe is limited to 16 KiB. Read the [field and vector format](../skills/mbar-icon-studio/SKILL.md) for details. The installed skill lives under `/Applications/MBAR.app/Contents/Resources/mbar-icon-studio/`.

### Design references · 设计参考

[Icons8 Agent Skills](https://github.com/icons8/agent-skills) 给了我们整套图标保持相同视觉规格的思路。[Animated SVG Icons](https://github.com/ConvenientSolutions/animated-svg-icons) 展示了如何让动效回应悬停等手势。[Universal SVG Icons MCP](https://github.com/awssat/mcp-universal-icons) 展示了如何把图标工作交给工具。MBAR 将这些思路应用到本地的双状态绘图格式和[标准输入输出接口](https://modelcontextprotocol.io/specification/2025-06-18/basic/transports)，不依赖这些服务或它们的图标库。
