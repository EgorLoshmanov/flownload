<img src="Icon/icon.svg" width="128" alt="">

# Flownload

[Русский](#русский) · [English](#english)

## Русский

Бесплатное приложение для Mac, которое скачивает видео с YouTube. Вставьте ссылку, выберите качество и звук, и файл появится в «Загрузках».

**[Скачать Flownload](../../releases/latest)**

Нужен Mac с чипом Apple (M1 или новее) и macOS 14 или новее. Устанавливать что-то ещё не нужно.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-ru-dark.png">
  <img src="docs/images/window-ru-light.png" width="600" alt="Окно Flownload: ссылка, обложка и название видео, выбор звука, список качеств от 144p до 1080p и кнопка «Скачать»">
</picture>

### Что умеет

- Скачивает обычные видео и Shorts в любом качестве, которое есть у видео, в том числе в 4K.
- Сохраняет видео со звуком, без звука или только звук.
- Видео до 1080p сразу открываются в QuickTime. Для качества выше поставьте галочку «Преобразовать для QuickTime» или возьмите бесплатный проигрыватель [VLC](https://www.videolan.org/vlc/).
- Когда YouTube меняет сайт, само получает исправления.
- Не просит войти в аккаунт и не собирает данные о вас.

Плейлисты, прямые эфиры, платные видео и те, для которых нужно войти в аккаунт, Flownload не скачивает.

### Как установить

1. [Скачайте](../../releases/latest) файл `Flownload.dmg` и откройте его двойным щелчком.
2. В появившемся окне перетащите Flownload на папку Applications («Программы»).

### Первый запуск

У Flownload нет платного сертификата Apple, поэтому в первый раз macOS его остановит. Разрешить запуск нужно один раз.

1. Откройте Flownload из папки «Программы». macOS сообщит, что файл не был открыт. Нажмите «Готово».
2. Откройте «Системные настройки», слева выберите «Конфиденциальность и безопасность» и прокрутите вниз до раздела «Безопасность».
3. Там написано, что Flownload заблокирован. Нажмите рядом «Все равно открыть».
4. macOS переспросит. Ещё раз нажмите «Все равно открыть», затем введите пароль от Mac или приложите палец к Touch ID.

Кнопка «Все равно открыть» видна около часа. Если её нет, повторите первый шаг.

Когда будет сохраняться первое видео, macOS может спросить, пускать ли Flownload в папку «Загрузки». Нажмите «Разрешить».

### Если что-то не работает

Flownload проверен на macOS 27, на более старых версиях пока нет. Если он не открывается или не скачивает видео, [напишите об этом](../../issues): укажите версию macOS и ссылку на видео.

### Скачивайте только то, на что у вас есть право

Например, свои видео, ролики со свободной лицензией или те, что разрешил скачать автор. Условия YouTube запрещают скачивать видео без разрешения.

Flownload не связан с YouTube и Google.

### Лицензии

Код Flownload открыт по лицензии [MIT](LICENSE). Внутри приложения лежат программы других авторов, у каждой своя лицензия: [yt-dlp](https://github.com/yt-dlp/yt-dlp) (GPL 3 или новее), [Deno](https://github.com/denoland/deno) (MIT), [ffmpeg](https://ffmpeg.org) (LGPL 2.1 или новее) и [dav1d](https://code.videolan.org/videolan/dav1d) (BSD). Тексты лицензий и ссылки на исходный код каждой программы собраны в [Licenses](Licenses/README.md).

### Как собрать самому

Нужны интернет и Command Line Tools с набором macOS SDK 26.5. Первая команда один раз готовит программы, которые лежат внутри приложения, вторая собирает его и открывает:

```bash
bash Helpers/prebuilt/fetch.sh && Helpers/ffmpeg/build.sh
scripts/build-app.sh && open build/Flownload.app
```

Все тесты запускает `scripts/test.sh`, файл `.dmg` собирает `scripts/build-dmg.sh`.

## English

A free Mac app that downloads videos from YouTube. Paste a link, choose the quality and audio, and the file appears in your Downloads folder.

**[Download Flownload](../../releases/latest)**

You need a Mac with Apple silicon (M1 or later) and macOS 14 or later. There is nothing else to install.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-en-dark.png">
  <img src="docs/images/window-en-light.png" width="600" alt="Flownload window with the link, the video’s cover and title, the audio choice, qualities from 144p to 1080p, and the Download button">
</picture>

### What it does

- Downloads regular videos and Shorts in any quality the video has, including 4K.
- Saves videos with audio, without audio, or the audio only.
- Videos up to 1080p open in QuickTime right away. For higher quality, select “Convert for QuickTime” or use the free [VLC](https://www.videolan.org/vlc/) player.
- Gets fixes on its own when YouTube changes its site.
- Never asks you to sign in and collects no data about you.

Flownload doesn’t download playlists, live streams, paid videos, or videos that require signing in.

### How to install

1. [Download](../../releases/latest) the `Flownload.dmg` file and double-click it.
2. In the window that opens, drag Flownload onto the Applications folder.

### Opening it for the first time

Flownload has no paid Apple certificate, so macOS stops it the first time. You only need to allow it once.

1. Open Flownload from the Applications folder. macOS says that it was not opened. Click Done.
2. Open System Settings, choose Privacy & Security on the left, and scroll down to Security.
3. It says that Flownload was blocked. Click Open Anyway next to it.
4. macOS asks again. Click Open Anyway once more, then enter your Mac password or use Touch ID.

The Open Anyway button stays there for about an hour. If you don’t see it, repeat step 1.

When the first video is being saved, macOS may ask whether Flownload can access your Downloads folder. Click Allow.

### If something doesn’t work

Flownload has been tested on macOS 27 but not on earlier versions yet. If it doesn’t open or can’t download a video, [let us know](../../issues). Include your macOS version and the video link.

### Only download videos you have the right to

For example, your own videos, freely licensed ones, or those the author lets you download. YouTube’s terms forbid downloading videos without permission.

Flownload is not affiliated with YouTube or Google.

### Licenses

Flownload’s code is open under the [MIT License](LICENSE). The app contains programs by other authors, each under its own license: [yt-dlp](https://github.com/yt-dlp/yt-dlp) (GPL 3 or later), [Deno](https://github.com/denoland/deno) (MIT), [ffmpeg](https://ffmpeg.org) (LGPL 2.1 or later), and [dav1d](https://code.videolan.org/videolan/dav1d) (BSD). The license texts and links to each program’s source code are in [Licenses](Licenses/README.md).

### How to build it yourself

You need an internet connection and Command Line Tools with macOS SDK 26.5. The first command prepares the programs that go inside the app and is needed only once. The second one builds the app and opens it:

```bash
bash Helpers/prebuilt/fetch.sh && Helpers/ffmpeg/build.sh
scripts/build-app.sh && open build/Flownload.app
```

`scripts/test.sh` runs all the tests, and `scripts/build-dmg.sh` makes the `.dmg` file.
