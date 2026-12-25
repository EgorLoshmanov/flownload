#!/bin/bash
# Собирает файл для скачивания и проверяет его: build/Flownload.dmg
set -euo pipefail
cd "$(dirname "$0")/.."

DMG="build/Flownload.dmg"

scripts/build-app.sh

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/disk"
cp -cR build/Flownload.app "$work/disk/"
# Человек перетаскивает приложение на эту ссылку, и оно попадает в «Программы».
ln -s /Applications "$work/disk/Applications"

# Формат ULMO сжимает сильнее остальных и открывается на всех macOS, для которых сделано приложение.
hdiutil create -quiet -ov -volname Flownload -srcfolder "$work/disk" -fs APFS -format ULMO "$DMG"

scripts/check-dmg.sh
