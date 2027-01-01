#!/bin/sh
# Builds "Orca Voice.app" into build/. Pass --install to copy it to /Applications as well.
set -e
cd "$(dirname "$0")/.."
swift build -c release --product orca-voice
APP="build/Orca Voice.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/orca-voice" "$APP/Contents/MacOS/orca-voice"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>orca-voice</string>
  <key>CFBundleIdentifier</key><string>io.github.orca-voice</string>
  <key>CFBundleName</key><string>Orca Voice</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>Orca Voice uses the microphone to send what you say to your chat in Orca.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Orca Voice turns what you say into text on this Mac.</string>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict>
</plist>
PLIST
for LANGUAGE in en ja zh-Hans; do
  mkdir -p "$APP/Contents/Resources/$LANGUAGE.lproj"
  cp "Resources/$LANGUAGE.strings" "$APP/Contents/Resources/$LANGUAGE.lproj/InfoPlist.strings"
done
codesign --force --sign - "$APP"
echo "Built: $APP"
if [ "$1" = "--install" ]; then
  rm -rf "/Applications/Orca Voice.app"
  cp -R "$APP" /Applications/
  echo "Installed: /Applications/Orca Voice.app"
fi
