#!/bin/bash
# Скачивает yt-dlp и Deno тех версий, что записаны в versions.txt, сверяет контрольные суммы
# и раскладывает программы:
#   downloads/helpers/yt-dlp/yt-dlp_macos (рядом его папка _internal и version.txt с номером версии)
#   downloads/helpers/deno
# Архивы остаются в downloads/archives/, поэтому повторный запуск ничего не скачивает.
#
# Запуск: bash Helpers/prebuilt/fetch.sh
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
downloads=$(cd "$here/../.." && pwd)/downloads
archives=$downloads/archives
helpers=$downloads/helpers

fail() {
  echo "Ошибка: $*" >&2
  exit 1
}

sha256() {
  /usr/bin/shasum -a 256 < "$1" | /usr/bin/cut -d ' ' -f 1
}

# Запускается ли программа и та ли у неё версия.
has_version() { # программа, версия
  local output
  output=$("$1" --version 2>/dev/null) || return 1
  case " ${output//$'\n'/ } " in *" $2 "*) return 0 ;; *) return 1 ;; esac
}

# Всё недоделанное лежит здесь и исчезает при любом завершении.
mkdir -p "$archives" "$helpers"
work=$(/usr/bin/mktemp -d "$downloads/.fetch.XXXXXX")
trap 'rm -rf "$work"' EXIT

while read -r name version url expected <&3 || [ -n "$name" ]; do
  case $name in '' | \#*) continue ;; esac

  archive=$archives/$name-$version.zip
  if [ -e "$archive" ]; then
    actual=$(sha256 "$archive")
    if [ "$actual" != "$expected" ]; then
      rm -f "$archive"
      fail "архив $name $version испорчен, поэтому он отклонён и удалён." \
        "Запустите скрипт ещё раз: он скачает архив заново." \
        "Ожидалась сумма $expected, получилась $actual."
    fi
  else
    echo "$name $version: скачиваю $url"
    /usr/bin/curl --fail --location --silent --show-error --retry 3 --connect-timeout 20 \
      --output "$work/archive.zip" "$url" ||
      fail "не удалось скачать $name $version. Проверьте интернет и запустите скрипт ещё раз."
    actual=$(sha256 "$work/archive.zip")
    [ "$actual" = "$expected" ] ||
      fail "контрольная сумма скачанного $name $version не совпала с versions.txt, файл отклонён." \
        "Ожидалась $expected, получилась $actual."
    mv "$work/archive.zip" "$archive"
  fi

  case $name in
    yt-dlp) program=$helpers/yt-dlp/yt-dlp_macos ;;
    deno) program=$helpers/deno ;;
    *) fail "в versions.txt неизвестная программа «$name»." ;;
  esac

  if ! has_version "$program" "$version"; then
    /usr/bin/unzip -q "$archive" -d "$work/$name"
    has_version "$work/$name/$(basename "$program")" "$version" ||
      fail "$name $version распакован, но не запускается."
    if [ "$name" = yt-dlp ]; then
      rm -rf "$helpers/yt-dlp"
      mv "$work/yt-dlp" "$helpers/yt-dlp"
    else
      mv -f "$work/$name/$(basename "$program")" "$program"
    fi
  fi
  # По этому файлу приложение узнаёт версию, не запуская программу.
  if [ "$name" = yt-dlp ]; then echo "$version" > "$helpers/yt-dlp/version.txt"; fi
  echo "$name $version: готово, $program"
done 3< "$here/versions.txt"
