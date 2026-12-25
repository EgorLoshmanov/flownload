# Пробные части видео для загрузки

YouTube отдаёт картинку и звук отдельными файлами. Эти четыре файла устроены так же, и тесты раздают их со своего сервера вместо YouTube. Имя файла — номер формата, под которым такой же приходит с YouTube.

| Файл | Что внутри |
|---|---|
| `137.mp4` | Картинка avc1, 1920×1080, 30 кадров в секунду |
| `313.webm` | Картинка VP9, 3840×2160, 30 кадров в секунду. Взята из [../convert/vp9-aac.mp4](../convert) |
| `140.m4a` | Звук AAC |
| `251.webm` | Звук Opus |

Каждый длится 2 секунды. Метки те же, что в [../convert/README.md](../convert/README.md): номер кадра внизу и большой белый квадрат, под который звучит сигнал. Поэтому тест видит, что картинка и звук после соединения не расходятся.

## Как сделаны

Программой ffmpeg 8.1.1 из Homebrew, запускать из этой папки:

```bash
graph="color=0x1C2A3A:1920x1080:30:2[back];color=0x803018:200x200:30:2[box]"
graph+=";[back][box]overlay='120+800*t':620"
graph+=",drawbox=120:120:480:480:white:fill:enable='between(mod(t,0.4),0.199,0.299)'"
for bit in 0 1 2 3 4 5 6; do
    graph+=",drawbox=$((120 + 180 * bit)):840:120:120:white:fill:enable='bitand(n,$((1 << bit)))'"
done
graph+=",setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709"
TONE='0.4*sin(2*PI*1000*t)*between(mod(t,0.4),0.2,0.3)'
SOUND="aevalsrc='$TONE|$TONE':s=48000:d=2"

ffmpeg -y -f lavfi -i "$graph" -c:v libx264 -preset slow -crf 32 -pix_fmt yuv420p -g 30 -bf 2 \
    -movflags +dash+delay_moov+frag_keyframe -brand dash 137.mp4
ffmpeg -y -i ../convert/vp9-aac.mp4 -map 0:v -c copy 313.webm
ffmpeg -y -f lavfi -i "$SOUND" -c:a aac -b:a 96k -movflags +dash+delay_moov -frag_duration 1000000 -brand dash 140.m4a
ffmpeg -y -f lavfi -i "$SOUND" -c:a libopus -b:a 96k 251.webm
```
