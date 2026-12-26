---
name: mbar-icon-studio
description: Design original MBAR menu bar icon recipes for static or animated shelf icons, coordinated sets, off/on interaction, notification dots and KeepingYouAwake indicators. Produce importable JSON without modifying installed apps.
---

# MBAR icon studio

Work in the user's language. Turn the brief into one importable JSON object per app. If the user pasted a draft, keep the settings they did not ask to change. For a set, choose a common weight, optical size, corner treatment and motion tempo before drawing the first icon. Look at an example only when relevant.

## Start with a brief

Use any supplied prompt first. For a new design, fill in the subject, interaction and color. MBAR 0.8.4 also offers eight editable templates in **Create with AI → Fill In a Template…** or **AI 创作 → 填写模板…**. They cover outline to fill, hover rotation, a swing on press, a pulse while on, static artwork, a notification dot, a vector drawing and animation of a saved original.

| Intent | English | 简体中文 |
| --- | --- | --- |
| State change | [Coffee cup]. Thin outline, fill [black] when on, bounce on hover. | [咖啡杯]，细线空心，开启时填充[黑色]，悬停轻跳。 |
| Motion | [Fan]. Spin slowly on hover. Use adaptive colors. | [风扇]，悬停慢速旋转，自动配色。 |
| Accent | [Bell]. Toggle on click. Add a notification dot at the upper right when on. | [铃铛]，点击切换，开启时在右上角加通知圆点。 |
| Custom drawing | Draw a static vector [mountain] with [regular] strokes. | 自绘静态矢量[山峰]，使用[标准]线条。 |

## Design the resting and active states together

- Fit a 24 × 24 artboard into an 18 pt status slot. Keep 2 units of optical margin, a stable baseline, open counters, and at least 2 units between details. A readable silhouette matters more than a decorative contour.
- Use a distinct shape change such as outline → fill. Color can reinforce state. Leave colors unspecified to inherit the shelf's adaptive foreground. If black is requested, give the user a dark-background warning outside the JSON when possible.
- Use `source` to keep an existing saved icon. If the request is for original artwork, author new paths. Use a named SF Symbol for standard macOS metaphors. Avoid copying another app's artwork.
- Separate interaction from measurement. Use `keepAwake` only for `info.marcel-dierkes.KeepingYouAwake`. The adapter reads the actual app's signal while the shelf is open. Never describe a generic click toggle as an external status indicator.
- Prefer one purposeful movement. Use a centered rotor for `spin`, an attention cue for `pulse`, and a small response for `bob` or `swing`. Avoid relying on motion for meaning. MBAR respects Reduce Motion.

## Version 1 format

Required fields are `version` (integer 1), `off`, `on`, `weight`, `state`, `motion`, `trigger` and `seconds`. Optional `offColor` and `onColor` are hex sRGB strings such as `#087B76`. MBAR 0.8.4 adds four optional overlay fields below. Omit them for 0.8.3. Maximum 16 KiB of UTF-8. Exclude unknown fields, executable code, URLs, image data, filesystem paths and bundle IDs.

| Field | Allowed values |
| --- | --- |
| off, on | `source`, a valid local SF Symbol name, or a `draw:` string. For a static drawing repeat the same name or path. |
| weight | `light`, `regular`, `bold`. Applies to symbols and stroked paths. |
| state | `still`, `hover`, `press`, `toggle` (session-local after a successful primary action), `keepAwake` (dedicated adapter only). |
| motion | `none`, `spin`, `pulse`, `bob`, `swing` |
| trigger | `hover`, `always` while displayed, or `active` for the on state. Avoid active with still. |
| seconds | Numeric period from 0.5 through 8. |
| offOverlay, onOverlay | Each is a `draw:` path. Use for a small accent over the base artwork, including `source`. Supply both to keep it visible in both states. |
| offOverlayColor, onOverlayColor | Optional `#RGB` or `#RRGGBB` per overlay. Omit when the matching path is absent. |

A drawing starts with `draw:`. Separate up to 16 layers with `|`. Each layer begins with `stroke M` or `fill M` and uses space-separated absolute commands. Origin is top left, x increases rightward and y downward. All coordinates including control points are in [0, 24]. Use `M x y`, `L x y`, `Q cx cy x y`, `C cx1 cy1 cx2 cy2 x y` or `Z`. Every segment needs an explicit command. Fill uses even-odd winding for cutouts. Limit each layer to 256 tokens and each drawing to 3072 bytes.

## Deliver and check

If the user has connected the optional MBAR stdio MCP, use `mbar_icon_example` for a reference, `mbar_icon_prompt` for a brief, and `mbar_icon_preview` to check the JSON and inspect an off/on contact sheet before delivery. Supply the app’s bundle ID only when needed for the KeepingYouAwake adapter. Recipes based on `source` can only be previewed inside MBAR because the MCP does not load user artwork. Without MCP, follow the format above and keep the user’s local preview step.

When the user wants clipboard output, return exactly the JSON object without fences or commentary. For files, deliver named `.json` recipes with a brief usage note. Never overwrite a saved icon or change privacy settings. Test both states at 18 pt on light and dark, verify an idle pose under Reduce Motion, and confirm that right-click still reaches the app. When you cannot run MBAR, distinguish schema review from live validation.

Import via **Menu Bar Apps → Icon… → Icon Studio… → Recipe → Import JSON…** or **Create with AI → Paste AI Recipe**. **Save to Library…** stores a reusable copy. **Apply to Shelf** changes this app's shelf icon only after the user approves the preview.

中文界面可从 **菜单栏应用 → 图标… → 图标工坊… → 方案 → 导入 JSON…** 打开，也可在 **AI 创作 → 粘贴 AI 方案** 载入。**存入图标库…** 仅保存副本。用户确认预览后，再用 **应用到下拉栏**。

Examples in `examples/` include `awake-cup.json` for real sleep prevention, `wind.json` for a spinning hover, `orbit.json` for a local marker, `press-moon.json` for a momentary gesture, `still-mountain.json` for a static custom path and `signal-dot.json` for an on-state overlay.
