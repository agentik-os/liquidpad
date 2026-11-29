#!/bin/bash
# Build LiquidPad and assemble a runnable .app bundle.
set -e
cd "$(dirname "$0")"

echo "▸ Building arm64…"
swift build -c release
# Cross-compile Intel, don't run the toolchain under Rosetta: `arch -x86_64 swift build`
# re-execs the native swiftpm, which happily rebuilds arm64 into the arm64 directory and
# leaves .build/x86_64-apple-macosx empty — the lipo below then failed on a missing file.
echo "▸ Building x86_64…"
swift build -c release --arch x86_64
APP="LiquidPad.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
# Universal main binary (arm64 + x86_64) so Intel Macs run it and auto-update too.
lipo -create \
  ".build/arm64-apple-macosx/release/LiquidPad" \
  ".build/x86_64-apple-macosx/release/LiquidPad" \
  -output "$APP/Contents/MacOS/LiquidPad"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
[ -f Resources/MenuBarIcon.png ] && cp Resources/MenuBarIcon.png "$APP/Contents/Resources/MenuBarIcon.png"
# Bundle the marimba notification sounds (Sounds/*.mp3 → Resources/Sounds).
if [ -d Sounds ] && ls Sounds/*.mp3 >/dev/null 2>&1; then
  mkdir -p "$APP/Contents/Resources/Sounds"
  cp Sounds/*.mp3 "$APP/Contents/Resources/Sounds/"
  echo "▸ Bundled $(ls Sounds/*.mp3 | wc -l | tr -d ' ') notification sound(s)"
fi

# Embed Sparkle (silent auto-update). The binary loads @rpath/Sparkle.framework,
# so copy the framework into Frameworks/ and add the matching rpath.
ditto ".build/release/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/LiquidPad" 2>/dev/null || true

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>LiquidPad</string>
    <key>CFBundleDisplayName</key>     <string>LiquidPad</string>
    <key>CFBundleExecutable</key>      <string>LiquidPad</string>
    <key>CFBundleIdentifier</key>      <string>com.agentik.liquidpad</string>
    <key>CFBundleVersion</key>         <string>3.64</string>
    <key>CFBundleShortVersionString</key><string>3.64</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleIconFile</key>        <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>  <string>14.0</string>
    <key>LSUIElement</key>             <true/>
    <key>NSCameraUsageDescription</key><string>Web apps like Google Meet use your camera for video calls.</string>
    <key>NSMicrophoneUsageDescription</key><string>Web apps like Google Meet use your microphone for calls.</string>
    <key>NSHighResolutionCapable</key> <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
    <key>SUFeedURL</key>               <string>https://github.com/agentik-os/liquidpad-releases/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key>           <string>tUNn6q4RYRTmz5eB73hBC7Gh/RQfeCk8LHbGoczQGhs=</string>
    <key>SUEnableAutomaticChecks</key> <true/>
    <key>SUAutomaticallyUpdate</key>   <true/>
    <key>SUScheduledCheckInterval</key><integer>3600</integer>
</dict>
</plist>
PLIST

# Ad-hoc sign so WKWebView's network process is allowed to run.
codesign --force --deep --sign - "$APP" 2>/dev/null || true

echo "Built $APP"
