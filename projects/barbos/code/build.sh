#!/bin/zsh
set -eu
TASK_ROOT="${0:A:h}"
TASK_STAGE=$(mktemp -d -t barbos-build)
trap 'rm -rf "$TASK_STAGE"' EXIT
TASK_APP="$TASK_STAGE/Barbos.app"
TASK_WIDGET="$TASK_APP/Contents/PlugIns/BarbosWidget.appex"
mkdir -p "$TASK_APP/Contents/MacOS" "$TASK_WIDGET/Contents/MacOS"
cp "$TASK_ROOT/Config/macOS-Info.plist" "$TASK_APP/Contents/Info.plist"
cp "$TASK_ROOT/Config/macOS-Widget-Info.plist" "$TASK_WIDGET/Contents/Info.plist"
mkdir -p "$TASK_APP/Contents/Resources/Telegram"
cp "$TASK_ROOT/Telegram/bridge.py" "$TASK_APP/Contents/Resources/Telegram/bridge.py"
cp "$TASK_ROOT/setup-telegram.sh" "$TASK_APP/Contents/Resources/Telegram/setup-telegram.sh"
mkdir -p "$TASK_APP/Contents/Resources/Jarvis"
cp "$TASK_ROOT/setup-jarvis.sh" "$TASK_APP/Contents/Resources/Jarvis/setup-jarvis.sh"
cp "$TASK_ROOT/TELEGRAM-VOICE.md" "$TASK_APP/Contents/Resources/TELEGRAM-VOICE.md"
cp "$TASK_ROOT/START-HERE-RU.md" "$TASK_APP/Contents/Resources/START-HERE-RU.md"
cp "$TASK_ROOT/PHONE-SETUP-RU.md" "$TASK_APP/Contents/Resources/PHONE-SETUP-RU.md"
cp "$TASK_ROOT/PHONE-LINK-RU.md" "$TASK_APP/Contents/Resources/PHONE-LINK-RU.md"
mkdir -p "$TASK_APP/Contents/Resources/Phone"
cp "$TASK_ROOT/Phone/service.py" "$TASK_ROOT/Phone/configure.py" "$TASK_ROOT/Phone/.env.example" "$TASK_ROOT/Phone/setup-phone.command" "$TASK_ROOT/Phone/start-phone.command" "$TASK_APP/Contents/Resources/Phone/"
mkdir -p "$TASK_APP/Contents/Resources/THIRD_PARTY"
cp "$TASK_ROOT/THIRD_PARTY/JARVIS-LICENSE.txt" "$TASK_APP/Contents/Resources/THIRD_PARTY/JARVIS-LICENSE.txt"
cp "$TASK_ROOT/THIRD_PARTY/NOTICE.md" "$TASK_APP/Contents/Resources/THIRD_PARTY/NOTICE.md"
swiftc -swift-version 5 -parse-as-library "$TASK_ROOT/Barbos.swift" "$TASK_ROOT"/Sources/*.swift -o "$TASK_APP/Contents/MacOS/Barbos" -framework SwiftUI -framework EventKit -framework AVFoundation -framework Speech -framework UserNotifications -framework Security -framework ServiceManagement
swiftc -swift-version 5 -parse-as-library -application-extension "$TASK_ROOT/Widget/BarbosWidget.swift" -o "$TASK_WIDGET/Contents/MacOS/BarbosWidget" -framework SwiftUI -framework WidgetKit
codesign --force --sign - --entitlements "$TASK_ROOT/Widget/Widget.entitlements" "$TASK_WIDGET"
cat > "$TASK_APP/Contents/Resources/BUILD.json" <<'JSON'
{"version":"0.8.0","features":["telegram","onboarding","wake-word","browser","notes","action-memory","phone-companion"]}
JSON
codesign --force --sign - "$TASK_APP"
codesign --verify --deep --verbose "$TASK_APP"
TASK_DEST="${BARBOS_BUILD_DEST:-$HOME/Applications/Barbos.app}"
mkdir -p "${TASK_DEST:h}"
# Preserve existing user data; only install application files after the whole build passes.
ditto "$TASK_APP" "$TASK_DEST"
