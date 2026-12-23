# Пробные ролики для преобразования

На них тесты проверяют преобразование для QuickTime. Каждый длится 2 секунды, звук — AAC или Opus, как на YouTube.

| Ролик | Кадр | Частота | Чем отличается |
|---|---|---|---|
| `vp9-aac.mp4` | 3840×2160 | 30 | |
| `av1-60fps-opus.mp4` | 3840×2160 | 60 | Звук Opus |
| `vp9-vertical-aac.mp4` | 2160×3840 | 29,97 | Вертикальный |
| `av1-hdr-aac.mp4` | 3840×2160 | 25 | 10 бит, HDR10 |
| `vp9-vfr-silent.mp4` | 3840×2160 | Переменная | Без звука, кадры стоят неровно |

**Метки.** По ним тесты видят, что все кадры на месте, а звук не расходится с картинкой:

- семь белых квадратов внизу — номер кадра в двоичной записи, младший разряд слева;
- большой белый квадрат вверху горит 0,1 с каждые 0,4 с, начиная с 0,2 с, и всё это время звучит сигнал 1000 Гц.

**Переменная частота.** Из каждых 7 кадров оставлены первые 4. Частота 63 и время в миллисекундах выбраны нарочно: обычную частоту ffmpeg угадывает сам, а здесь без `-fps_mode:v passthrough` он теряет 10 кадров из 72.

## Как сделаны

Программой ffmpeg 8.1.1 из Homebrew, запускать из этой папки:

```bash
# picture ширина высота частота
picture() {
    local graph="color=0x1C2A3A:${1}x$2:$3:2[back];color=0xE08030:360x360:$3:2[box]"
    graph+=";[back][box]overlay='120+900*t':$(($2 / 2 - 180))"
    graph+=",drawbox=120:120:480:480:white:fill:enable='between(mod(t,0.4),0.199,0.299)'"
    for bit in 0 1 2 3 4 5 6; do
        graph+=",drawbox=$((120 + 180 * bit)):$(($2 - 240)):120:120:white:fill:enable='bitand(n,$((1 << bit)))'"
    done
    echo "$graph"
}

# clip файл рисунок параметры…
clip() {
    local file=$1 graph=$2
    shift 2
    ffmpeg -y -f lavfi -i "$graph" -f lavfi -i "$SOUND" -map 0:v -movflags +faststart "$@" "$file"
}

TONE='0.4*sin(2*PI*1000*t)*between(mod(t,0.4),0.2,0.3)'
SOUND="aevalsrc='$TONE|$TONE':s=48000:d=2"
SDR="setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709"
HDR="format=yuv420p10le,setparams=range=tv:color_primaries=bt2020:color_trc=smpte2084:colorspace=bt2020nc"
LIGHT="mastering-display=G(0.265,0.69)B(0.15,0.06)R(0.68,0.32)WP(0.3127,0.329)L(1000,0.005):content-light=1000,400"
VP9=(-c:v libvpx-vp9 -pix_fmt yuv420p -crf 45 -b:v 0 -cpu-used 4 -row-mt 1)
AV1=(-c:v libsvtav1 -crf 45 -preset 8)
AAC=(-map 1:a -c:a aac)
OPUS=(-map 1:a -c:a libopus)

clip vp9-aac.mp4 "$(picture 3840 2160 30),$SDR" "${VP9[@]}" "${AAC[@]}"
clip av1-60fps-opus.mp4 "$(picture 3840 2160 60),$SDR" "${AV1[@]}" -pix_fmt yuv420p "${OPUS[@]}"
clip vp9-vertical-aac.mp4 "$(picture 2160 3840 30000/1001),$SDR" "${VP9[@]}" "${AAC[@]}"
clip av1-hdr-aac.mp4 "$(picture 3840 2160 25),$HDR" "${AV1[@]}" -pix_fmt yuv420p10le -svtav1-params "$LIGHT" "${AAC[@]}"
clip vp9-vfr-silent.mp4 "$(picture 3840 2160 63),select='lt(mod(n,7),4)',$SDR" "${VP9[@]}" \
    -fps_mode passthrough -video_track_timescale 1000
```
