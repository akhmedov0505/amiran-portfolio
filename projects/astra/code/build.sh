#!/bin/bash
# Собирает «Астра.app» рядом с этим файлом.
set -euo pipefail
cd "$(dirname "$0")"; A="build/Астра.app"
mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
swiftc -swift-version 5 -O -target arm64-apple-macos14.0 -o "$A/Contents/MacOS/Astra" Sources/*.swift
cp Info.plist "$A/Contents/"; [ -f AppIcon.icns ] && cp AppIcon.icns "$A/Contents/Resources/"
rm -rf "$A/Contents/Resources/Web"; cp -R Web "$A/Contents/Resources/"
S="$HOME/Library/Application Support/AstraCompanion/signing" # постоянная подпись: доступы не слетают после обновлений
if [ -f "$S/id" ]; then security unlock-keychain -p "$(cat "$S/pass")" "$S/astra.keychain-db"; codesign --force --keychain "$S/astra.keychain-db" --sign "$(cat "$S/id")" "$A"; else codesign --force --sign - "$A"; fi; echo "Готово: $A"
