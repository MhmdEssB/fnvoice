#!/bin/bash
# Builds FnVoice without Xcode and produces build/FnVoice.app (local signature).
# Usage: bash build.sh            -> builds build/FnVoice.app
#         bash build.sh --install  -> builds, then replaces /Applications/FnVoice.app
set -euo pipefail

cd "$(dirname "$0")"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
OUT="build"
APP="$OUT/FnVoice.app"

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS"

SOURCES=()
while IFS= read -r file; do SOURCES+=("$file"); done < <(find FnVoice -name '*.swift' | sort)

# 1. On-device engine (Telegram's TinyASR): fetched and built once. Apple silicon only.
[[ -f TinyASR/lib/libtinyasr.a && -f TinyASR/models/tinypar.tpar ]] || bash TinyASR/get-tinyasr.sh

# 2. The app
xcrun swiftc -O -parse-as-library \
    -target "arm64-apple-macos14.0" -sdk "$SDK" \
    -I TinyASR/include -L TinyASR/lib \
    "${SOURCES[@]}" -o "$APP/Contents/MacOS/FnVoice"
# Drop the debug symbols: they contain the path of the folder the app was built in.
strip -S -x "$APP/Contents/MacOS/FnVoice"

cp FnVoice/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp -R TinyASR/models "$APP/Contents/Resources/tinyasr"
cp TinyASR/LICENSE "$APP/Contents/Resources/tinyasr/LICENSE"
cp FnVoice/Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R FnVoice/Resources/en.lproj FnVoice/Resources/fr.lproj "$APP/Contents/Resources/"
printf 'APPL????' > "$APP/Contents/PkgInfo"
# The identifier and designated requirement are fixed, so macOS keeps the
# microphone, audio capture and Accessibility permissions across rebuilds.
codesign --force --sign - --identifier com.mhmdessb.fnvoice -r='designated => identifier "com.mhmdessb.fnvoice"' --entitlements FnVoice/FnVoice.entitlements "$APP"

echo "Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x FnVoice 2>/dev/null || true
    sleep 1
    rm -rf /Applications/FnVoice.app
    cp -R "$APP" /Applications/FnVoice.app
    open /Applications/FnVoice.app
    echo "Installed and relaunched: /Applications/FnVoice.app"
fi
