#!/bin/zsh
set -eu
TASK_JARVIS="$HOME/Library/Application Support/Barbos/jarvis"
[[ -d "$TASK_JARVIS/node_modules" ]] || { print 'Сначала запусти ~/Barbos/setup-jarvis.sh'; exit 1; }
cd "$TASK_JARVIS"
# Preserve the existing app. Effectful upstream MCP tools remain disabled by default.
export JARVIS_ALLOW_WRITES=0
exec npm start
