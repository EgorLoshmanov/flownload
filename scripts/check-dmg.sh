#!/bin/bash
# Проверяет готовый файл для скачивания: состав, подписи, версии программ и лицензии, и нет ли внутри личных данных.
# Запуск: scripts/check-dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."

DMG="build/Flownload.dmg"
problems=0

problem() {
    echo "Ошибка: $*" >&2
    problems=$((problems + 1))
}
# Печатает итог проверки, если с прошлого раза не нашлось новых ошибок.
passed() {
    [[ "$problems" -ne "$before" ]] || echo "$*"
    before=$problems
}
before=0

[[ -s "$DMG" ]] || { echo "Ошибка: нет файла $DMG. Соберите его: scripts/build-dmg.sh" >&2; exit 1; }

work="$(mktemp -d)"
trap 'hdiutil detach -quiet "$work/disk" 2>/dev/null || true; rm -rf "$work"' EXIT
mkdir "$work/disk" "$work/home"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$work/disk" "$DMG"
app="$work/disk/Flownload.app"
resources="$app/Contents/Resources"
helpers="$resources/Helpers"

megabytes=$(($(stat -f %z "$DMG") / 1000000))
[[ "$megabytes" -le 110 ]] || problem "файл весит $megabytes МБ, а должен около 100."
passed "Размер: $megabytes МБ."

content="$(ls "$work/disk" | tr '\n' ' ')"
[[ "$content" == "Applications Flownload.app " ]] || problem "на диске лежит не то: $content"
[[ "$(readlink "$work/disk/Applications")" == /Applications ]] || problem "ссылка на «Программы» ведёт не туда."
extra="$(find "$work/disk" \( -name .DS_Store -o -name '*.sh' -o -name .git \) -print | sed "s|$work/disk/||")"
[[ -z "$extra" ]] || problem "лишние файлы: $extra"
passed "На диске приложение и ссылка на «Программы», лишнего нет."

property() { plutil -extract "$1" raw "$app/Contents/Info.plist"; }
[[ "$(property CFBundleShortVersionString)" == "$(cat scripts/version.txt)" ]] || problem "версия приложения не та, что в scripts/version.txt."
[[ "$(property LSMinimumSystemVersion)" == 14.0 ]] || problem "приложение рассчитано не на macOS 14."
[[ "$(property FlownloadRepository)" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]] || problem "не записана страница на GitHub, и приложение не узнает о новой версии."
iconutil -c iconset "$resources/AppIcon.icns" -o "$work/icon.iconset" 2>/dev/null || true
[[ "$(ls "$work/icon.iconset" 2>/dev/null | wc -l)" -eq 10 ]] || problem "у значка есть не все размеры."
passed "Версия $(property CFBundleShortVersionString), macOS 14 и новее, значок во всех размерах. Страница: github.com/$(property FlownloadRepository)."

codesign --verify --deep --strict "$app" 2>/dev/null || problem "подпись приложения не сходится."
count=0
while IFS= read -r -d '' file; do
    [[ "$(file -b "$file")" == *Mach-O* ]] || continue
    count=$((count + 1))
    name="${file#"$app"/Contents/}"
    # Без верной подписи macOS не запустит программу на чипе Apple. Посторонние файлы вокруг программы запуску не мешают.
    codesign --verify --ignore-resources "$file" 2>/dev/null || problem "$name: подпись не сходится."
    [[ " $(lipo -archs "$file") " == *" arm64 "* ]] || problem "$name: не для чипа Apple."
    newest="$(otool -arch arm64 -l "$file" | awk '$1 == "minos" || (min && $1 == "version") {print $2; exit} $2 == "LC_VERSION_MIN_MACOSX" {min = 1}')"
    [[ "${newest%%.*}" -le 14 ]] || problem "$name: нужна macOS $newest."
    # Кроме частей самой macOS программа может брать только то, что лежит рядом с ней.
    foreign="$(otool -arch arm64 -L "$file" | awk 'NR > 1 {print $1}' | grep -vE '^(/usr/lib/|/System/|@)' || true)"
    [[ -z "$foreign" ]] || problem "$name: нужны посторонние файлы: $foreign"
done < <(find "$app" -type f -size +8k -print0)
[[ "$count" -gt 3 ]] || problem "внутри нет программ."
passed "Программ и библиотек внутри: $count. Подписи верны, все для чипа Apple и macOS 14, посторонних файлов не требуют."

# Запускает программу там, где нет ничего, кроме самой macOS, и сравнивает версию.
runs() { # название, версия, команда…
    local name="$1" version="$2" answer
    shift 2
    answer="$(env -i HOME="$work/home" PATH=/usr/bin:/bin "$@" 2>&1 | head -1)" || true
    [[ " $answer " == *" $version "* ]] || problem "$name: ожидалась версия $version, ответ «$answer»."
}
version_of() { awk -v name="$1" '$1 == name {print $2}' Helpers/*/versions.txt; }
runs yt-dlp "$(version_of yt-dlp)" "$helpers/yt-dlp/yt-dlp_macos" --version
runs Deno "$(version_of deno)" "$helpers/deno" --version
runs ffmpeg "$(version_of ffmpeg)" "$helpers/ffmpeg" -version
[[ "$(cat "$helpers/yt-dlp/version.txt" 2>/dev/null)" == "$(version_of yt-dlp)" ]] || problem "версия в yt-dlp/version.txt не та."
passed "yt-dlp, Deno и ffmpeg запускаются прямо с диска, версии верны."

while IFS= read -r file; do
    cmp -s "$file" "$resources/$file" || problem "внутри нет файла $file, или он другой."
done < <(find Licenses -type f ! -name check.sh ! -name .DS_Store)
cmp -s LICENSE "$resources/Licenses/LICENSE" || problem "внутри нет лицензии самого Flownload, или она другая."
passed "Все лицензии на месте."

# Сборщик записывает в программу пути к исходникам, а в них есть имя пользователя.
personal="$(grep -rlaF -e "$HOME" -e "/$(id -un)/" "$work/disk" | sed "s|$work/disk/||" || true)"
[[ -z "$personal" ]] || problem "внутри есть имя пользователя этого Mac: $personal"
passed "Личных данных внутри нет."

if [[ "$problems" -gt 0 ]]; then
    echo "Проблем: $problems." >&2
    exit 1
fi
echo "Файл проверен: $DMG"
echo "SHA-256: $(shasum -a 256 "$DMG" | cut -d ' ' -f 1)"
