#!/bin/zsh
set -eu
TASK_PHONE_ROOT="${0:A:h}"
TASK_PHONE_CONFIG="$HOME/Library/Application Support/Barbos/phone/.env"
[[ -f "$TASK_PHONE_CONFIG" ]] || { print 'Сначала запусти «Создать конфигурацию» в Барбосе.'; exit 1; }
exec /usr/bin/python3 "$TASK_PHONE_ROOT/service.py" --config "$TASK_PHONE_CONFIG"
