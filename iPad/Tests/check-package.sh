#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Hy-translator.swiftpm"
python3 ../Tests/single-file.py . "$RUNNER_TEMP/ContentView.swift"
xcrun --sdk iphoneos swiftc -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -target arm64-apple-ios16.0 -swift-version 6 -parse-as-library -emit-object "$RUNNER_TEMP/ContentView.swift" -o "$RUNNER_TEMP/ContentView.o"
echo "Single-file ContentView compiles for iOS under Swift 6"
xcodebuild -list -json | tee "$RUNNER_TEMP/schemes.json"
scheme=$(python3 -c 'import json,sys
d=json.load(open(sys.argv[1]))
s=next(iter(d.values()))["schemes"]
print(next((item for item in s if "Hy" in item),s[0]))' "$RUNNER_TEMP/schemes.json")
xcodebuild -scheme "$scheme" -destination 'generic/platform=iOS Simulator' -derivedDataPath "$RUNNER_TEMP/Derived" CODE_SIGNING_ALLOWED=NO -quiet build
target=$(find "$RUNNER_TEMP/Derived/Build/Products" -type d -name '*.app' -print -quit)
test -n "$target"
echo "Xcode built $target"
echo "PLAYGROUND_BUILD=$target" >> "$GITHUB_ENV"
