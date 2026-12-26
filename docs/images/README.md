# MBAR identity

The mark combines a menu-bar line, a downward chevron and a three-item shelf.
The teal gradient and rounded tile retain the app's original visual language.

The shelf-29 images are local macOS captures of MBAR using synthetic artwork,
system symbols and an isolated preferences suite. The before and after rows
use identical fixture inputs. No user desktop or third-party tray artwork is included.

`mbar-icon.png` is rendered by `scripts/make-icon.swift`; the same renderer builds
all sizes of the application's `AppIcon.icns`. It is deterministic AppKit artwork,
with no external image service or third-party logo assets.

Regenerate the documentation image:

```sh
swift scripts/make-icon.swift .build/brand.iconset
cp .build/brand.iconset/icon_512x512@2x.png docs/images/mbar-icon.png
```

## Shelf tour

The animated README strip is an illustration of four presets, with original vector icons, a left-to-right palette change and a brief lift as each icon changes. The app does not cycle through presets by itself. The first frame also serves as the reduced-motion fallback.

Run `./scripts/render-shelf-tour.sh` from the repository root with Xcode and ImageMagick 7 available. The Swift renderer reads MBARCore's preset definitions. The encoder shares a palette across each transition and exports a seamless 256-frame GIF at 25 frames per second.

The Icon Studio, permissions and layout screenshots use isolated windows with sample data. The coffee cup comparison comes from the bundled awake-cup recipe rendered by the local MCP preview tool.

## 0.8.4 in English and Simplified Chinese

Run `./scripts/render-shelf-tour.sh en` and `./scripts/render-shelf-tour.sh zh` to render the localized tours and their first frames. The command without a language retains the original two-line bilingual artwork for older releases.

The `084-en-` and `084-zh-` screenshots show the same settings, icon library, drawing canvas, template and spacing editor in isolated macOS windows. The coffee cup, star and other icons are examples. The spacing editor shows the default preview before any system changes.

All navigation badges in `badges/` are local, static SVGs with text alternatives in the README. They require no badge service or network requests to a third-party renderer.

## 0.8.6 screen access

The two `086-*-screen-access.png` images show the English and Simplified Chinese recording guides after an isolated simulated denial. They contain only the MBAR panel and its app icon. No privacy settings, installed app list or third-party menu artwork is shown.
