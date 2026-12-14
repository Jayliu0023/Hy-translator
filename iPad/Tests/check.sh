#!/bin/zsh
set -eu
setopt extendedglob
cd "${0:A:h}/../Hy-translator.swiftpm"
sdk=$(xcrun --sdk macosx --show-sdk-path)
out="${1:?Specify test output directory}"
mkdir -p "$out"
export HY_CHECK_OUT="$out"
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
app="$build_dir/HyPadCheck.app"
mkdir -p "$app/Contents/MacOS"
swiftc -parse-as-library -swift-version 6 -emit-object -target arm64-apple-macos15.0 LocalTranslation.swift -o "$build_dir/HyTranslation.o"
swiftc -sdk "$sdk" -target arm64-apple-ios18.0-macabi -Fsystem "$sdk/System/iOSSupport/System/Library/Frameworks" \
    -I "$sdk/System/iOSSupport/usr/include" -L "$sdk/System/iOSSupport/usr/lib" -swift-version 5 \
    -parse-as-library -D IPAD_CHECK *.swift~Package.swift ../Tests/DeviceChecks.swift -o "$app/Contents/MacOS/HyPadCheck"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>HyPadCheck</string>
<key>CFBundleExecutable</key><string>HyPadCheck</string>
<key>CFBundleIdentifier</key><string>local.hytranslator.ipadcheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
plutil -replace CFBundleIdentifier -string "local.hytranslator.ipadcheck.$RANDOM" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
"$app/Contents/MacOS/HyPadCheck"
