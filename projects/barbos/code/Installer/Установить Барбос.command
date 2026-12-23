#!/bin/zsh
set -eu
TASK_PACKAGE="${0:A:h}"
TASK_SOURCE="$TASK_PACKAGE/Barbos.app"
TASK_HELPER="$TASK_PACKAGE/BarbosInstallHelper"
TASK_APPS="$HOME/Applications"
TASK_TARGET="$TASK_APPS/Barbos.app"
TASK_STAGE=""
TASK_BACKUP=""
TASK_CHANGED=0
TASK_COMPLETE=0
function finish_install() {
  TASK_RESULT=$?
  if [[ $TASK_COMPLETE != 1 && $TASK_CHANGED == 1 && -n "$TASK_BACKUP" && -d "$TASK_BACKUP" ]]; then
    if [[ -d "$TASK_TARGET" ]]; then
      TASK_FAILED="$TASK_BACKUP-failed-new-build"
      /bin/mv "$TASK_TARGET" "$TASK_FAILED" || true
    fi
    if /bin/mv "$TASK_BACKUP" "$TASK_TARGET"; then
      print 'Предыдущая сборка восстановлена; личные данные не менялись.'
    else
      print "Не удалось автоматически вернуть старую сборку. Она сохранена здесь: $TASK_BACKUP"
    fi
  fi
  if [[ -n "$TASK_STAGE" && -d "$TASK_STAGE" ]]; then /bin/rm -rf "$TASK_STAGE"; fi
  if [[ $TASK_COMPLETE != 1 ]]; then print 'Установка не завершилась. Скопируй сообщение об ошибке выше.'; fi
  if [[ -t 0 ]]; then read -r '?Нажми Enter, чтобы закрыть установщик…' || true; fi
  return $TASK_RESULT
}
trap finish_install EXIT
print 'Установка Барбоса 0.8 с голосом и сообщениями на iPhone'
[[ -x "$TASK_HELPER" && -d "$TASK_SOURCE" ]] || { print 'Сначала распакуй весь ZIP. Установщик и Barbos.app должны лежать рядом.'; exit 1; }
"$TASK_HELPER" verify "$TASK_SOURCE"
/usr/bin/codesign --verify --deep --strict "$TASK_SOURCE"
if [[ "${1:-}" == '--check-only' ]]; then
  TASK_COMPLETE=1
  print 'Пакет проверен. Приложения и личные данные не изменены.'
  exit 0
fi
/bin/mkdir -p "$TASK_APPS"
TASK_STAGE=$(/usr/bin/mktemp -d "$TASK_APPS/.barbos-install.XXXXXX")
/usr/bin/ditto "$TASK_SOURCE" "$TASK_STAGE/Barbos.app"
"$TASK_HELPER" verify "$TASK_STAGE/Barbos.app"
/usr/bin/codesign --verify --deep --strict "$TASK_STAGE/Barbos.app"
"$TASK_HELPER" stop
if [[ -e "$TASK_TARGET" ]]; then
  TASK_BACKUP_ROOT="$HOME/Library/Application Support/Barbos/Backups/Apps"
  /bin/mkdir -p "$TASK_BACKUP_ROOT"
  TASK_STAMP=$(/bin/date +%Y%m%d-%H%M%S)
  TASK_BACKUP="$TASK_BACKUP_ROOT/Barbos-before-0.8-$TASK_STAMP-$RANDOM.app"
  /bin/mv "$TASK_TARGET" "$TASK_BACKUP"
  TASK_CHANGED=1
fi
/bin/mv "$TASK_STAGE/Barbos.app" "$TASK_TARGET"
"$TASK_HELPER" verify "$TASK_TARGET"
/usr/bin/codesign --verify --deep --strict "$TASK_TARGET"
TASK_COMPLETE=1
print "Установлено: $TASK_TARGET"
print 'В новом окне должно быть написано «Барбос 0.8 · Голос и iPhone».'
if /usr/bin/open -n "$TASK_TARGET"; then
  print 'Запуск передан macOS. Слева выбери «Начать» или Telegram.'
else
  print 'Файлы установлены, но macOS не открыла окно. Finder → ⌘⇧G → ~/Applications/Barbos.app.'
fi
