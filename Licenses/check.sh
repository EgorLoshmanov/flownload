#!/bin/bash
# Проверяет, что лицензии готовы к публикации:
#   - у каждой программы из файлов versions.txt есть папка с полными текстами лицензий;
#   - версия и адрес исходного кода в README.md те же, что в versions.txt;
#   - тексты, собранные для определённой версии, не остались от прежней;
#   - в LICENSE вписано имя автора.
#
# Запуск: bash Licenses/check.sh            без интернета
#         bash Licenses/check.sh --online   проверяет ещё, что адреса исходного кода открываются
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/.." && pwd)
readme=$here/README.md
problems=0

problem() {
  echo "Ошибка: $*" >&2
  problems=$((problems + 1))
}

online=no
case "$#:${1:-}" in
  0:) ;;
  1:--online) online=yes ;;
  *) echo "Запуск: bash Licenses/check.sh [--online]" >&2; exit 2 ;;
esac

lower() {
  printf '%s' "$1" | /usr/bin/tr '[:upper:]' '[:lower:]'
}

# Убирает пробелы по краям.
trim() {
  local text=$1
  text=${text#"${text%%[![:space:]]*}"}
  printf '%s' "${text%"${text##*[![:space:]]}"}"
}

# В versions.txt записан адрес скачивания. Если это готовая программа со страницы выпуска
# на GitHub, исходный код той же версии лежит по соседнему адресу, иначе это сам архив.
source_link() { # адрес из versions.txt
  local tag
  case $1 in
    https://github.com/*/releases/download/*)
      tag=${1#*/releases/download/}
      printf '%s' "${1%%/releases/download/*}/tree/${tag%%/*}"
      ;;
    *) printf '%s' "$1" ;;
  esac
}

# Папка программы. Большие и малые буквы не важны: в versions.txt «deno», а папка «Deno».
find_folder() { # программа
  local folder
  for folder in "$here"/*/; do
    [ -d "$folder" ] || continue
    folder=${folder%/}
    if [ "$(lower "${folder##*/}")" = "$(lower "$1")" ]; then
      printf '%s' "$folder"
      return
    fi
  done
}

check_texts() { # программа, версия, папка
  local file first count=0
  while IFS= read -r file; do
    count=$((count + 1))
    if ! /usr/bin/grep -q '[^[:space:]]' "$file"; then
      problem "$1: файл ${file#"$root"/} пустой."
      continue
    fi
    # У текстов, собранных для определённой версии, она стоит в первой строке после названия.
    IFS= read -r first < "$file" || true
    case "$(lower "$first") " in
      *"$(lower "$1 $2") "*) ;;
      *"$(lower "$1") "[0-9]*) problem "$1: файл ${file#"$root"/} собран не для версии $2: «$first»." ;;
    esac
  done < <(/usr/bin/find "$3" -type f ! -name '.*')
  [ "$count" -gt 0 ] || problem "$1: в папке ${3#"$root"/} нет текста лицензии."
}

# Таблиц в README две, на русском и на английском, поэтому строк о каждой программе тоже две.
check_readme() { # программа, версия, адрес исходного кода, папка
  local line name version license link folder rows=0
  while IFS= read -r line; do
    case $line in '| ['*) ;; *) continue ;; esac
    IFS='|' read -r _ name version license link _ <<< "$line"
    folder=${name#*](}
    folder=${folder%%)*}
    name=${name#*[}
    name=${name%%]*}
    [ "$(lower "$name")" = "$(lower "$1")" ] || continue
    rows=$((rows + 1))
    version=$(trim "$version")
    link=$(trim "$link")
    [ "$version" = "$2" ] || problem "$1: в README версия «$version», а в versions.txt $2."
    [ "$link" = "$3" ] || problem "$1: в README адрес «$link», а версии $2 соответствует $3"
    [ -n "$(trim "$license")" ] || problem "$1: в README не названа лицензия."
    [ -z "$4" ] || [ "$folder" = "${4##*/}" ] ||
      problem "$1: в README ссылка на папку «$folder», а папка называется «${4##*/}»."
  done < "$readme"
  [ "$rows" -eq 2 ] || problem "$1: в таблицах README строк о программе $rows, а должно быть 2, по одной на каждом языке."
}

check_link() { # адрес
  local code
  code=$(/usr/bin/curl --head --location --silent --retry 2 --connect-timeout 20 --max-time 60 \
    --output /dev/null --write-out '%{http_code}' "$1") || true
  case $code in 2??) return ;; esac
  # Некоторые сайты отвечают только на обычный запрос. Просим первый байт.
  code=$(/usr/bin/curl --range 0-0 --location --silent --retry 2 --connect-timeout 20 --max-time 60 \
    --output /dev/null --write-out '%{http_code}' "$1") || true
  case $code in
    2??) ;;
    000) problem "не удалось проверить $1: сайт не ответил. Проверьте интернет и запустите ещё раз." ;;
    *) problem "адрес не открывается, код ответа $code: $1" ;;
  esac
}

[ -s "$readme" ] || { echo "Ошибка: нет файла Licenses/README.md." >&2; exit 1; }

for list in "$root/Helpers/prebuilt/versions.txt" "$root/Helpers/ffmpeg/versions.txt"; do
  [ -s "$list" ] || { problem "нет файла ${list#"$root"/}."; continue; }
  while read -r name version url _ || [ -n "$name" ]; do
    case $name in
      '' | \#*) continue ;;
      meson | ninja) continue ;; # инструменты сборки, в приложение они не попадают
    esac
    before=$problems
    folder=$(find_folder "$name")
    if [ -n "$folder" ]; then
      check_texts "$name" "$version" "$folder"
    else
      problem "$name: в Licenses нет папки с лицензией."
    fi
    check_readme "$name" "$version" "$(source_link "$url")" "$folder"
    [ "$problems" -ne "$before" ] || echo "${folder##*/} $version: тексты лицензий, версия и адрес исходного кода на месте."
  done < "$list"
done

if [ ! -s "$root/LICENSE" ]; then
  problem "нет файла LICENSE с лицензией самого Flownload."
elif /usr/bin/grep -q 'AUTHOR_NAME' "$root/LICENSE"; then
  problem "в LICENSE вместо имени автора стоит AUTHOR_NAME."
fi

if [ "$online" = yes ]; then
  echo "Проверяю адреса исходного кода."
  before=$problems
  count=0
  while IFS= read -r link; do
    count=$((count + 1))
    check_link "$link"
  done < <(/usr/bin/find "$here" -type f \( -name README.md -o -name SOURCES.txt \) -exec \
    /usr/bin/grep -hoE 'https?://[^][:space:]|()<>]+' {} + | /usr/bin/sort -u)
  [ "$problems" -ne "$before" ] || echo "Адреса открываются: $count."
fi

if [ "$problems" -gt 0 ]; then
  echo "Проблем: $problems." >&2
  exit 1
fi
echo "Лицензии готовы."
