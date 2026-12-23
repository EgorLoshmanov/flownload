#!/bin/bash
# Собирает ffmpeg и ffprobe для Flownload из исходного кода.
# Запускается без параметров из любой папки: Helpers/ffmpeg/build.sh
# Что внутри и почему, написано в README.md рядом.

set -euo pipefail

# Скрипт перезапускает себя в чистом окружении: программы из Homebrew
# и чужие настройки вроде CFLAGS не должны попасть в сборку.
if [ "${FLOWNLOAD_CLEAN:-}" != 1 ]; then
    exec /usr/bin/env -i FLOWNLOAD_CLEAN=1 HOME="$HOME" TMPDIR="${TMPDIR:-/tmp}" \
        LANG=en_US.UTF-8 PATH=/usr/bin:/bin:/usr/sbin:/sbin \
        /usr/bin/arch -arm64 /bin/bash "$0"
fi

cd "$(dirname "$0")"
HERE=$PWD
cd ../..
WORK=$PWD/downloads/ffmpeg-build # архивы, журналы и промежуточные файлы
OUT=$PWD/downloads/helpers       # готовые программы

JOBS=6
MIN_MACOS=14.0
export DEVELOPER_DIR=/Library/Developer/CommandLineTools
export SDKROOT=$DEVELOPER_DIR/SDKs/MacOSX26.5.sdk
export MACOSX_DEPLOYMENT_TARGET=$MIN_MACOS

fail() {
    echo "Ошибка: $*" >&2
    exit 1
}

# field ffmpeg 2 — второй столбец строки ffmpeg в versions.txt
field() {
    awk -v name="$1" -v column="$2" '$1 == name { print $column }' "$HERE/versions.txt"
}

archive() {
    local url
    url=$(field "$1" 3)
    echo "$WORK/dist/${url##*/}"
}

checksum_matches() {
    [ -f "$1" ] && [ "$(shasum -a 256 "$1" | cut -d ' ' -f 1)" = "$2" ]
}

# Скачивает файл из versions.txt и сверяет контрольную сумму.
fetch() {
    local url sum file
    url=$(field "$1" 3)
    sum=$(field "$1" 4)
    file=$(archive "$1")
    checksum_matches "$file" "$sum" && return
    echo "Скачиваю ${url##*/}"
    curl --fail --location --silent --show-error --retry 3 --output "$file.part" "$url" ||
        fail "не удалось скачать $url"
    checksum_matches "$file.part" "$sum" || {
        rm "$file.part"
        fail "контрольная сумма ${url##*/} не совпала с versions.txt"
    }
    mv "$file.part" "$file"
}

# Выполняет шаг и пишет его вывод в журнал, а при сбое показывает конец журнала.
step() {
    local title=$1 log=$WORK/logs/$2.log
    shift 2
    echo "$title"
    "$@" >"$log" 2>&1 || {
        tail -n 30 "$log" >&2
        fail "шаг не удался, полный журнал: $log"
    }
}

# Всё, от чего зависит результат, и сам результат.
fingerprint() (
    cat "$HERE/versions.txt" "$HERE/build.sh" "$SDKROOT/SDKSettings.json" | shasum -a 256
    clang --version
    cd "$OUT"
    shasum -a 256 ffmpeg ffprobe licenses/ffmpeg/* licenses/dav1d/*
)

configure_dav1d() {
    /usr/bin/python3 -I tools/meson.py setup dav1d-build "dav1d-$(field dav1d 2)" \
        --prefix="$WORK/build/dav1d" --libdir=lib --buildtype=release \
        --default-library=static --wrap-mode=nodownload \
        -Denable_tools=false -Denable_tests=false
}

configure_ffmpeg() (
    options=(
        --arch=arm64 --cc=clang --pkg-config=../tools/pkg-config

        # Сначала выключаем всё. --enable-gpl и --enable-nonfree не добавлять:
        # лицензия должна остаться LGPL.
        --disable-everything --disable-autodetect --disable-network
        --disable-avdevice --disable-ffplay --disable-doc --disable-debug
        --disable-iamf --disable-unstable
        # Код из libjpeg: его лицензия требует отдельной приписки.
        --disable-error-resilience --disable-faan
        # libavutil/aarch64/crc.S помечен GPL, хотя включён по умолчанию.
        --disable-arm-crc --disable-pmull --disable-eor3

        # Файлы, которые отдаёт YouTube, и файлы, которые сохраняем мы.
        --enable-protocol=file,pipe
        --enable-demuxer=mov,matroska,mpegts
        --enable-muxer=mp4,ipod
        --enable-parser=h264,hevc,vp9,av1,aac,opus
        --enable-bsf=aac_adtstoasc,extract_extradata

        # Чтение: программное и на чипе.
        --enable-libdav1d --enable-videotoolbox
        --enable-decoder=h264,hevc,vp9,libdav1d,av1,aac,opus
        --enable-hwaccel=h264_videotoolbox,hevc_videotoolbox,vp9_videotoolbox,av1_videotoolbox

        # Запись.
        --enable-encoder=hevc_videotoolbox,h264_videotoolbox,aac
        --enable-filter=scale,aresample
    )
    cd ffmpeg && ln -s "../ffmpeg-$(field ffmpeg 2)" src && src/configure "${options[@]}"
)

# configure верит названию параметра, а не тексту в файлах. Поэтому ищем GPL сами
# во всех файлах, из которых получился код. Пустые объекты не считаются.
check_license() {
    local used=$WORK/logs/ffmpeg-sources.txt gpl
    find . -name '*.o' -print0 | xargs -0 nm -gUA 2>/dev/null | sed 's/\.o:.*/.d/' | sort -u |
        xargs cat 2>/dev/null | tr -s ' \\' '\n' | grep '^src/' | sort -u >"$used" || true
    [ -s "$used" ] || fail "не удалось составить список исходных файлов"
    gpl=$(xargs grep -l 'GNU General Public License' <"$used" | xargs grep -L Lesser || true)
    [ -z "$gpl" ] || fail "в программу попали файлы под GPL: $gpl"
}

check_program() {
    local foreign
    [ "$(lipo -archs "$1")" = arm64 ] || fail "$1 собран не только для чипов Apple"
    vtool -show-build "$1" | grep "minos $MIN_MACOS\$" >/dev/null ||
        fail "в свойствах $1 указана не macOS $MIN_MACOS"
    foreign=$(otool -L "$1" | tail -n +2 | grep -vE '^[[:space:]]+(/usr/lib|/System)/' || true)
    [ -z "$foreign" ] || fail "$1 зависит от посторонних библиотек: $foreign"
    ! grep -qF -e "$HOME" -e "$WORK" "$1" || fail "внутри $1 остался путь к папке этого компьютера"
    codesign --verify --strict "$1" || fail "у $1 неверная подпись"
    "./$1" -version | grep "^$1 version $(field ffmpeg 2) " >/dev/null || fail "$1 не запускается"
}

[ -d "$SDKROOT" ] || fail "нет набора $SDKROOT, он входит в Command Line Tools"

if [ -f "$WORK/built.txt" ] && [ "$(fingerprint 2>/dev/null)" = "$(cat "$WORK/built.txt")" ]; then
    echo "Всё уже собрано, папка $OUT"
    exit 0
fi

rm -rf "$WORK/build" "$WORK/logs" "$WORK/built.txt"
mkdir -p "$WORK/dist" "$WORK/logs" "$WORK/build/tools" "$WORK/build/ffmpeg"
for name in ffmpeg dav1d meson ninja; do
    fetch "$name"
done

cd "$WORK/build"
tar -xf "$(archive ffmpeg)"
tar -xf "$(archive dav1d)"
unzip -q "$(archive meson)" -d tools/meson
unzip -q "$(archive ninja)" -d tools/ninja

cat >tools/meson.py <<'END'
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "meson"))
from mesonbuild.mesonmain import main
sys.exit(main())
END

# Замена pkg-config: configure спрашивает её только о dav1d.
# Пути считаются от папки build/ffmpeg.
cat >tools/pkg-config <<'END'
#!/bin/sh
case "$*" in
    --version) echo 1.0 ;;
    *--exists*dav1d*) ;;
    *--cflags*dav1d*) echo "-I../dav1d/include" ;;
    *--libs*dav1d*) echo "-L../dav1d/lib -ldav1d" ;;
    *--variable=includedir*dav1d*) echo "../dav1d/include" ;;
    *) exit 1 ;;
esac
END
chmod +x tools/pkg-config

NINJA=$(echo "$PWD"/tools/ninja/*.data/scripts/ninja)
export NINJA
step "Настраиваю dav1d $(field dav1d 2)" dav1d-configure configure_dav1d
step "Собираю dav1d" dav1d-build "$NINJA" -C dav1d-build -j "$JOBS" install
step "Настраиваю ffmpeg $(field ffmpeg 2)" ffmpeg-configure configure_ffmpeg
step "Собираю ffmpeg и ffprobe" ffmpeg-build make -C ffmpeg -j "$JOBS" ffmpeg ffprobe

echo "Проверяю"
cd ffmpeg
check_license
check_program ffmpeg
check_program ffprobe

mkdir -p "$OUT/licenses/ffmpeg" "$OUT/licenses/dav1d"
cp src/COPYING.LGPLv2.1 src/LICENSE.md "$OUT/licenses/ffmpeg/"
cp "../dav1d-$(field dav1d 2)/COPYING" "$OUT/licenses/dav1d/"
for program in ffmpeg ffprobe; do
    cp "$program" "$OUT/$program.new"
    mv "$OUT/$program.new" "$OUT/$program"
done

fingerprint >"$WORK/built.txt"
rm -rf "$WORK/build"
echo "Готово за $SECONDS с, папка $OUT"
