#!/bin/zsh
set -eu
TASK_ROOT="${0:A:h}"
TASK_PACKAGE="$HOME/Downloads/Барбос-0.8"
mkdir -p "$TASK_PACKAGE"
BARBOS_BUILD_DEST="$TASK_PACKAGE/Barbos.app" "$TASK_ROOT/build.sh"
swiftc -swift-version 5 "$TASK_ROOT/Installer/InstallHelper.swift" -o "$TASK_PACKAGE/BarbosInstallHelper" -framework AppKit
codesign --force --sign - "$TASK_PACKAGE/BarbosInstallHelper"
cp "$TASK_ROOT/Installer/Установить Барбос.command" "$TASK_PACKAGE/Установить Барбос.command"
cp "$TASK_ROOT/START-HERE-RU.md" "$TASK_PACKAGE/ИНСТРУКЦИЯ.md"
cp "$TASK_ROOT/PHONE-LINK-RU.md" "$TASK_PACKAGE/ТЕЛЕФОН-И-ГОЛОС.md"
chmod +x "$TASK_PACKAGE/Установить Барбос.command" "$TASK_PACKAGE/BarbosInstallHelper"
"$TASK_PACKAGE/BarbosInstallHelper" verify "$TASK_PACKAGE/Barbos.app"
/bin/zsh "$TASK_PACKAGE/Установить Барбос.command" --check-only
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$TASK_PACKAGE" "$HOME/Downloads/Барбос-0.8.zip"
print "Готов пакет: $TASK_PACKAGE"
