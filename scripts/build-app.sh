#!/bin/bash
# Собирает приложение: build/Flownload.app
# Собрать и сразу открыть: scripts/build-app.sh && open build/Flownload.app
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh

APP="build/Flownload.app"
ICON="build/AppIcon.icns"

build() { swift build -c release --product Flownload ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"} "$@"; }

# Из одного рисунка делает значок со всеми размерами, которые нужны macOS.
make_icon() {
    local work size
    work="$(mktemp -d)"
    mkdir "$work/AppIcon.iconset"
    sips -s format png Icon/icon.svg --out "$work/full.png" >/dev/null
    for size in 16 32 128 256 512; do
        sips -z "$size" "$size" "$work/full.png" --out "$work/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
        sips -z "$((size * 2))" "$((size * 2))" "$work/full.png" --out "$work/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$work/AppIcon.iconset" -o "$ICON"
    rm -rf "$work"
}

mkdir -p build
build
[[ "$ICON" -nt Icon/icon.svg ]] || make_icon

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(build --show-bin-path)/Flownload" "$APP/Contents/MacOS/Flownload"
cp "$ICON" "$APP/Contents/Resources/AppIcon.icns"
sed "s/__VERSION__/$(cat scripts/version.txt)/" scripts/Info.plist > "$APP/Contents/Info.plist"
cp -R scripts/Resources/ "$APP/Contents/Resources/"

# Программы-помощники лежат среди ресурсов, а не в Contents/Helpers: там подпись требует, чтобы каждый файл был программой.
mkdir "$APP/Contents/Resources/Helpers"
for part in yt-dlp deno ffmpeg; do
    if [[ -e "downloads/helpers/$part" ]]; then
        cp -cR "downloads/helpers/$part" "$APP/Contents/Resources/Helpers/"
    else
        echo "Внимание: приложение собрано без $part, нет downloads/helpers/$part." >&2
    fi
done

codesign --force --sign - "$APP"
echo "Готово: $APP"
