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
