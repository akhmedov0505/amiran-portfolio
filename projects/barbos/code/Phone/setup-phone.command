#!/bin/zsh
set -eu
TASK_PHONE_ROOT="${0:A:h}"
/usr/bin/python3 "$TASK_PHONE_ROOT/configure.py"
/usr/bin/open -a TextEdit "$HOME/Library/Application Support/Barbos/phone/.env"
