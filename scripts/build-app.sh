#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app_dir="${MBAR_APP_DIR:-$PWD/dist/MBAR.app}"
case "$app_dir" in /*) ;; *) echo 'MBAR_APP_DIR must be an absolute path.' >&2; exit 1 ;; esac
# Only refuse to overwrite the bundle being executed; installed copies are independent.
for pid in $(pgrep -x MBAR || true); do
  executable="$(ps -p "$pid" -o comm=)"
  if [[ "$executable" == "$app_dir/Contents/MacOS/MBAR" ]]; then
    echo 'Quit this MBAR bundle before rebuilding it.' >&2
    exit 1
  fi
done
swift build -c release
bin_dir="$(swift build -c release --show-bin-path)"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$bin_dir/MBAR" "$app_dir/Contents/MacOS/MBAR"
cp LICENSE THIRD_PARTY_NOTICES.md "$app_dir/Contents/Resources/"
skill="$app_dir/Contents/Resources/mbar-icon-studio"
mkdir -p "$skill/examples"
cp skills/mbar-icon-studio/SKILL.md skills/mbar-icon-studio/SKILL.zh-Hans.md "$skill/"
cp skills/mbar-icon-studio/examples/*.json "$skill/examples/"
for lang in en zh-Hans; do
  mkdir -p "$app_dir/Contents/Resources/$lang.lproj"
  cp "Sources/MBARCore/Resources/$lang.lproj/Localizable.strings" "$app_dir/Contents/Resources/$lang.lproj/"
  cp "Resources/$lang.lproj/InfoPlist.strings" "$app_dir/Contents/Resources/$lang.lproj/"
done
mkdir -p .build/MBAR.iconset
swift scripts/make-icon.swift "$PWD/.build/MBAR.iconset"
iconutil -c icns .build/MBAR.iconset -o "$app_dir/Contents/Resources/AppIcon.icns"
cat > "$app_dir/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.qiushan.MBAR</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string></array>
<key>CFBundleName</key><string>MBAR</string>
<key>CFBundleDisplayName</key><string>MBAR</string>
<key>CFBundleExecutable</key><string>MBAR</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.8.7</string>
<key>CFBundleVersion</key><string>36</string>
<key>LSMinimumSystemVersion</key><string>27.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSScreenCaptureUsageDescription</key><string>MBAR captures menu bar icons when you request a snapshot or enable live refresh. Live frames stay in memory only while the shelf is open. No audio is captured.</string>
</dict></plist>
PLIST
codesign --force --sign "${SIGNING_IDENTITY:--}" "$app_dir"
codesign --verify --strict "$app_dir"
plutil -lint "$app_dir/Contents/Info.plist"
echo "$app_dir"
