#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Hy-translator.swiftpm"
sources=()
for file in *.swift; do
    if [[ $file != Package.swift ]]; then sources+=("$file"); fi
done
if [[ $1 == device ]]; then
    xcrun --sdk iphoneos swiftc -target arm64-apple-ios18.0 -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -swift-version 5 -parse-as-library -module-name AppModule "${sources[@]}" -o "$RUNNER_TEMP/HyPad"
    file "$RUNNER_TEMP/HyPad"
    exit
fi

device=$(xcrun simctl list devices available --json | python3 -c '
import json,sys
devices=json.load(sys.stdin)["devices"]
pairs=[(tuple(map(int,r.rsplit("iOS-",1)[-1].split("-"))),d) for r,items in devices.items() if "iOS-26-" in r for d in items if "iPad" in d["name"]]
if not pairs: raise SystemExit("No iPad with iOS 26 runtime")
v,d=max(pairs,key=lambda p:(p[0][:2]==(26,5),p[0],"Air" in p[1]["name"],"11-inch" in p[1]["name"]))
print(d["name"],v,file=sys.stderr)
print(d["udid"])')
xcrun simctl boot "$device" || xcrun simctl bootstatus "$device" -b
app="$RUNNER_TEMP/HyPadCheck.app"
mkdir -p "$app"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>HyPadCheck</string>
<key>CFBundleIdentifier</key><string>local.hytranslator.ipadcheck</string>
<key>CFBundleExecutable</key><string>HyPadCheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>MinimumOSVersion</key><string>18.0</string>
<key>UIDeviceFamily</key><array><integer>2</integer></array>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
</dict></plist>
PLIST
xcrun --sdk iphonesimulator swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target "$(uname -m)-apple-ios18.0-simulator" -D IPAD_CHECK -swift-version 5 -parse-as-library -module-name AppModule "${sources[@]}" ../Tests/DeviceChecks.swift -o "$app/HyPadCheck"
codesign --force --sign - "$app"
xcrun simctl bootstatus "$device" -b
if [[ -n "${PLAYGROUND_BUILD:-}" ]]; then
    bundle=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$PLAYGROUND_BUILD/Info.plist")
    xcrun simctl install "$device" "$PLAYGROUND_BUILD"
    xcrun simctl launch "$device" "$bundle"
    sleep 6
    xcrun simctl spawn "$device" launchctl list | grep -F "$bundle" | grep -E '^[0-9]+'
    echo "Production playground launched and remained alive"
    xcrun simctl terminate "$device" "$bundle"
fi
xcrun simctl install "$device" "$app"
log="$RUNNER_TEMP/check.log"
xcrun simctl launch --stdout="$log" --stderr="$RUNNER_TEMP/stderr.log" "$device" local.hytranslator.ipadcheck
for i in {1..125}; do
    if grep -Eq 'COMPLETE|FAIL' "$log" 2>/dev/null; then break; fi
    sleep 1
done
cat "$log"
if ! grep -q 'IPAD COMPATIBILITY CHECKS COMPLETE' "$log"; then
    tail -60 "$RUNNER_TEMP/stderr.log"
    exit 1
fi
