#!/bin/zsh
set -eu
TASK_JARVIS="$HOME/Library/Application Support/Barbos/jarvis"
command -v git >/dev/null || { print 'Нужен git (Command Line Tools).'; exit 1; }
command -v node >/dev/null || { print 'Нужен Node.js 20 или новее.'; exit 1; }
node -e 'if(Number(process.versions.node.split(".")[0]) < 20) process.exit(1)'
if [[ ! -d "$TASK_JARVIS" ]]; then
  TASK_DOWNLOAD=$(mktemp -d -t barbos-jarvis)
  trap 'rm -rf "$TASK_DOWNLOAD"' EXIT
  git clone --depth 1 https://github.com/adewaskar/jarvis.git "$TASK_DOWNLOAD/source"
  mkdir -p "${TASK_JARVIS:h}"
  mv "$TASK_DOWNLOAD/source" "$TASK_JARVIS"
fi
[[ -f "$TASK_JARVIS/package-lock.json" && -f "$TASK_JARVIS/bridge/server.mjs" ]] || { print 'В папке нет ожидаемого проекта Jarvis; данные не изменены.'; exit 1; }
cd "$TASK_JARVIS"
npm ci
print 'Jarvis установлен отдельно; память и приложение Барбос сохранены.'
