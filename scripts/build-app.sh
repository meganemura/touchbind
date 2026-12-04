#!/bin/sh
# Builds build/$name.app. The product name lives only here: the app reads it from its bundle.
# A stable signing identity keeps the macOS permissions across builds. An ad hoc signature loses them each time.
set -eu
name=TouchBind
bundle_id=io.github.meganemura.$(echo "$name" | tr '[:upper:]' '[:lower:]')
version=0.1.0

cd "$(dirname "$0")/.."
swift build -c release
app=build/$name.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/NativeTouch "$app/Contents/MacOS/$name"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$bundle_id</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleExecutable</key><string>$name</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
iconset=build/AppIcon.iconset
mkdir -p "$iconset"
swift scripts/make-icon.swift build/AppIcon.png
for size in 16 32 128 256 512; do
    sips -z $size $size build/AppIcon.png --out "$iconset/icon_${size}x${size}.png" > /dev/null
    sips -z $((size * 2)) $((size * 2)) build/AppIcon.png --out "$iconset/icon_${size}x${size}@2x.png" > /dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
identity=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}
codesign --force --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
echo "$app"
