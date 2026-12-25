# Лицензии

Код самого Flownload распространяется по лицензии MIT, её текст лежит в файле `LICENSE` проекта.

Внутри приложения есть готовые программы других авторов. Flownload запускает их отдельно и не меняет, только одинаковые копии библиотеки Python внутри yt-dlp заменены ссылками на одну из них. У каждой программы своя лицензия, полные тексты лежат в папках рядом с этим файлом.

| Программа | Версия | Лицензия | Исходный код этой версии |
| --- | --- | --- | --- |
| [yt-dlp](yt-dlp) | 2026.12.12 | GNU GPL 3 или новее | https://github.com/yt-dlp/yt-dlp/tree/2026.12.12 |
| [Deno](Deno) | 2.9.10 | MIT | https://github.com/denoland/deno/tree/v2.9.10 |
| [ffmpeg](ffmpeg) | 9.1 | GNU LGPL 2.1 или новее | https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz |
| [dav1d](dav1d), часть ffmpeg | 1.5.5 | BSD с двумя условиями | https://downloads.videolan.org/pub/videolan/dav1d/1.5.5/dav1d-1.5.5.tar.xz |

- **yt-dlp.** Собственный код yt-dlp свободен от ограничений (Unlicense). Но в готовую программу для macOS входят Python и библиотеки, одна из них под лицензией GPL, поэтому программа целиком распространяется по GPL 3 или новее. Где взять исходный код каждой её части, написано в [yt-dlp/SOURCES.txt](yt-dlp/SOURCES.txt).
- **Deno.** Внутри много библиотек других авторов. Их список, лицензии и адреса исходного кода лежат в [Deno/THIRD_PARTY_LICENSES.txt](Deno/THIRD_PARTY_LICENSES.txt).
- **ffmpeg и dav1d.** Архивы с их исходным кодом и скрипт, которым они собраны, лежат на странице загрузки Flownload рядом с приложением.

Здесь указаны версии, которые входят в скачанное приложение. Потом Flownload сам обновляет yt-dlp с его официальной страницы, лицензии новой версии приходят вместе с ней.

# Licenses

Flownload's own code is under the MIT License. Its text is in the project's `LICENSE` file.

The app contains ready-made programs by other authors. Flownload runs them separately and does not change them, except that identical copies of the Python library inside yt-dlp are replaced with links to one of them. Each program has its own license. The full texts are in the folders next to this file.

| Program | Version | License | Source code of this version |
| --- | --- | --- | --- |
| [yt-dlp](yt-dlp) | 2026.12.12 | GNU GPL 3 or later | https://github.com/yt-dlp/yt-dlp/tree/2026.12.12 |
| [Deno](Deno) | 2.9.10 | MIT | https://github.com/denoland/deno/tree/v2.9.10 |
| [ffmpeg](ffmpeg) | 9.1 | GNU LGPL 2.1 or later | https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz |
| [dav1d](dav1d), part of ffmpeg | 1.5.5 | BSD 2-Clause | https://downloads.videolan.org/pub/videolan/dav1d/1.5.5/dav1d-1.5.5.tar.xz |

- **yt-dlp.** Its own code is free of restrictions (Unlicense). The ready-made program for macOS also contains Python and libraries, one of them under the GPL, so the program as a whole is under GPL 3 or later. [yt-dlp/SOURCES.txt](yt-dlp/SOURCES.txt) says where to get the source code of every part.
- **Deno.** It contains many libraries by other authors. They are listed with their licenses and source code addresses in [Deno/THIRD_PARTY_LICENSES.txt](Deno/THIRD_PARTY_LICENSES.txt).
- **ffmpeg and dav1d.** Their source code archives and the script that builds them are on the Flownload download page, next to the app.

These are the versions inside the app as downloaded. Later Flownload updates yt-dlp from its official page, and the licenses of the new version come with it.
