#!/bin/bash
# Build VoxTap.app (macOS). Usage: ./build.sh [--install]
set -e
cd "$(dirname "$0")"
export SDKROOT="${SDKROOT:-$(xcrun --show-sdk-path)}"
APP="${APP_OUT:-VoxTap.app}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
ICON_HASH=$(shasum make_icon.swift | awk '{print $1}')
ICON_CACHE="/tmp/voxtap_icon_${ICON_HASH}.icns"
if [ ! -f "$ICON_CACHE" ]; then
    swift make_icon.swift "$ICON_CACHE"
fi
cp "$ICON_CACHE" "$APP/Contents/Resources/AppIcon.icns"
swiftc -O -Xlinker -dead_strip -target arm64-apple-macos13 Localization.swift VoiceCatalog.swift main.swift -o /tmp/voxtap_arm64
swiftc -O -Xlinker -dead_strip -target x86_64-apple-macos13 Localization.swift VoiceCatalog.swift main.swift -o /tmp/voxtap_x86
lipo -create /tmp/voxtap_arm64 /tmp/voxtap_x86 -output "$APP/Contents/MacOS/VoxTap"
rm -f /tmp/voxtap_arm64 /tmp/voxtap_x86
strip -x "$APP/Contents/MacOS/VoxTap"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.lianglive.voxtap</string>
<key>CFBundleName</key><string>VoxTap</string>
<key>CFBundleDisplayName</key><string>VoxTap</string>
<key>CFBundleExecutable</key><string>VoxTap</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1.0</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHumanReadableCopyright</key><string>MIT License - LIANG LIVE</string>
</dict></plist>
EOF
codesign --force --sign "${SIGN_ID:--}" "$APP"
echo "Built $APP"

if [ "$1" = "--install" ] || [ "${INSTALL:-0}" = "1" ]; then
    pkill -x VoxTap 2>/dev/null || true
    sleep 0.3
    rm -rf "/Applications/VoxTap.app"
    ditto "$APP" "/Applications/VoxTap.app"
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/VoxTap.app" 2>/dev/null || true
    open "/Applications/VoxTap.app"
    echo "Installed and launched /Applications/VoxTap.app"
fi
