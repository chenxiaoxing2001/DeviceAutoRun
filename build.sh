#!/bin/zsh
set -eu
cd "$(dirname "$0")"
app=自动运行.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cat > "$app/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.cxx.DeviceAutoRun</string>
<key>CFBundleName</key><string>自动运行</string>
<key>CFBundleExecutable</key><string>Auto</string>
<key>CFBundleShortVersionString</key><string>1.6.0</string>
<key>CFBundleVersion</key><string>7</string>
<key>LSUIElement</key><true/>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>Auto.icns</string>
</dict></plist>
PLIST
python3 icon.py
swiftc -vfsoverlay "$PWD/overlay.yaml" -module-cache-path .modules -parse-as-library Auto.swift Login.swift -o "$app/Contents/MacOS/Auto"
cp 规则.json "$app/Contents/Resources/DefaultRules.json"
codesign --force --sign - "$app"
