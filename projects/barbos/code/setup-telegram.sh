#!/bin/zsh
set -eu
TASK_ENV="$HOME/Library/Application Support/Barbos/telegram-venv"
if [[ ! -x "$TASK_ENV/bin/python" ]]; then
  /usr/bin/python3 -m venv "$TASK_ENV"
fi
exec "$TASK_ENV/bin/python" -m pip install 'Telethon>=1.40,<2'
