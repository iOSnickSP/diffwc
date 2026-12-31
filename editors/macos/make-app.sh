#!/bin/sh
# Build an unsigned, locally usable diffwc.app next to this script.
set -eu
cd "$(dirname "$0")"
version=$(sed -n 's/^__version__ = "\(.*\)"$/\1/p' ../../diffwc/__init__.py)
swift build -c release
app=build/diffwc.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/DiffwcViewer" "$app/Contents/MacOS/"
cp AppIcon.icns "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.iosnicksp.diffwc</string>
  <key>CFBundleName</key><string>diffwc</string>
  <key>CFBundleExecutable</key><string>DiffwcViewer</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "$PWD/$app"
