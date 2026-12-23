#!/bin/zsh
set -eu
TASK_ROOT="${0:A:h}"
TASK_BIN=$(mktemp -t barbos-tests)
trap 'rm -f "$TASK_BIN"' EXIT
swiftc -swift-version 5 -parse-as-library "$TASK_ROOT/Sources/Core.swift" "$TASK_ROOT/Sources/BuildInfo.swift" "$TASK_ROOT/Sources/PhoneModels.swift" "$TASK_ROOT/Sources/Companion.swift" "$TASK_ROOT/Sources/ModelClient.swift" "$TASK_ROOT/Sources/JarvisBridge.swift" "$TASK_ROOT/Sources/VoiceOutput.swift" "$TASK_ROOT/Tests/Tests.swift" -framework AVFoundation -framework Security -framework Combine -o "$TASK_BIN"
"$TASK_BIN"

/usr/bin/python3 "$TASK_ROOT/Tests/test_telegram.py"

/usr/bin/python3 "$TASK_ROOT/Tests/test_phone.py"
