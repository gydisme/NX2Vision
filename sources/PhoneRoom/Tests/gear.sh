#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
: "${SIM:?Set SIM to a booted iOS simulator UDID}"
D="$PWD/../../build-phone/gear/harness"
APP="$D/GearCheck.app"
ID=local.nx2apple.gearcheck
mkdir -p "$APP"
cat App/PhoneRoomHost.swift Tests/Gear.swift > "$D/Check.swift"
cp -R App/*.lproj "$APP/"
cd "$D"
cat > "$APP/Info.plist" <<'EOF'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.nx2apple.gearcheck</string>
<key>CFBundleExecutable</key><string>GearCheck</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleName</key><string>GearCheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
</dict></plist>
EOF
xcrun --sdk iphonesimulator swiftc -g -parse-as-library -target arm64-apple-ios26.0-simulator -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" Check.swift -o "$APP/GearCheck"
codesign --force --sign - "$APP"
xcrun simctl install "$SIM" "$APP"
DATA=$(xcrun simctl get_app_container "$SIM" "$ID" data)
LOG="$DATA/Documents/gear-test.txt"
for language in en ja; do
  : > "$LOG"
  xcrun simctl launch --terminate-running-process "$SIM" "$ID" -AppleLanguages "($language)" -TestLanguage "$language"
  captured=false
  for step in $(seq 1 50); do
    sleep 1
    if [ -s "$LOG" ] && [ "$captured" = false ]; then
      sleep 2
      xcrun simctl io "$SIM" screenshot "menu-$language.png"
      captured=true
    fi
    if grep -q 'library to next game' "$LOG"; then break; fi
  done
  cat "$LOG"
  grep -q 'library to next game' "$LOG" || exit 1
done
