extension Problem {
    /// Что сказать человеку: что случилось и что теперь делать.
    public var message: ProblemMessage {
        switch self {
        // Ссылка
        case .noLink: ProblemMessage(
            title: Phrase(ru: "Здесь нет ссылки", en: "There’s no link here"),
            advice: Phrase(ru: "Скопируйте адрес видео на YouTube и вставьте его.", en: "Copy the address of a YouTube video and paste it.")
        )
        case .otherSite: ProblemMessage(
            title: Phrase(ru: "Это ссылка на другой сайт", en: "This link leads to another site"),
            advice: Phrase(ru: "Скачать можно только видео с YouTube.", en: "Only YouTube videos can be downloaded.")
        )
        case .playlist: ProblemMessage(
            title: Phrase(ru: "Это ссылка на весь плейлист", en: "This link leads to a whole playlist"),
            advice: Phrase(ru: "Вставьте ссылку на одно видео из него.", en: "Paste a link to one video from it.")
        )
        case .notVideo: ProblemMessage(
            title: Phrase(ru: "По этой ссылке нет видео", en: "This link doesn’t lead to a video"),
            advice: Phrase(ru: "Откройте видео на YouTube и скопируйте его адрес.", en: "Open a video on YouTube and copy its address.")
        )

        // Видео
        case .unavailable: ProblemMessage(
            title: Phrase(ru: "Видео недоступно", en: "This video is unavailable"),
            // О платном фильме YouTube пишет то же самое, если не продаёт его в этой стране.
            advice: Phrase(
                ru: "Возможно, его удалили, это платный фильм или в ссылке опечатка.",
                en: "It may have been removed, it may be a paid film, or the link has a typo."
            )
        )
        case .privateVideo: ProblemMessage(
            title: Phrase(ru: "Это закрытое видео", en: "This video is private"),
            advice: Phrase(
                ru: "Его видят только те, кому автор дал доступ, поэтому скачать его нельзя.",
                en: "Only people invited by the author can watch it, so it can’t be downloaded."
            )
        )
        case .ageRestricted: ProblemMessage(
            title: Phrase(ru: "Видео с возрастным ограничением", en: "This video is age-restricted"),
            advice: Phrase(
                ru: "Для него нужен вход в аккаунт, поэтому скачать его нельзя.",
                en: "It requires signing in, so it can’t be downloaded."
            )
        )
        case .membersOnly: ProblemMessage(
            title: Phrase(ru: "Видео для спонсоров канала", en: "This video is for channel members"),
            advice: Phrase(
                ru: "Для него нужна платная подписка, поэтому скачать его нельзя.",
                en: "It requires a paid membership, so it can’t be downloaded."
            )
        )
        case .paid: ProblemMessage(
            title: Phrase(ru: "Это платное видео", en: "This is a paid video"),
            advice: Phrase(ru: "Скачать можно только бесплатные видео.", en: "Only free videos can be downloaded.")
        )
        case .blockedInCountry: ProblemMessage(
            title: Phrase(ru: "Видео закрыто для вашей страны", en: "Not available in your country"),
            advice: Phrase(
                ru: "Так решил автор или владелец прав, поэтому скачать его нельзя.",
                en: "Its author or rights holder blocked it there, so it can’t be downloaded."
            )
        )
        case .live: ProblemMessage(
            title: Phrase(ru: "Эфир или премьера ещё не закончились", en: "This stream or premiere isn’t over yet"),
            advice: Phrase(
                ru: "Скачать видео можно будет, когда появится запись.",
                en: "You can download the video once the recording is available."
            )
        )

        // Компьютер и сеть
        case .noInternet: ProblemMessage(
            // Бывает, что интернет есть, а YouTube не отвечает.
            title: Phrase(ru: "Нет связи с YouTube", en: "Can’t reach YouTube"),
            advice: Phrase(ru: "Проверьте интернет и повторите.", en: "Check your internet connection and try again.")
        )
        case .diskFull: ProblemMessage(
            title: Phrase(ru: "На диске не хватает места", en: "Not enough disk space"),
            advice: Phrase(
                ru: "Освободите место или выберите качество поменьше.",
                en: "Free up some space or choose a lower quality."
            )
        )
        case .folderUnavailable: ProblemMessage(
            title: Phrase(ru: "Не получается сохранить в эту папку", en: "Can’t save to this folder"),
            advice: Phrase(
                ru: "Проверьте, подключён ли диск, или выберите другую папку.",
                en: "Make sure the disk is connected, or choose another folder."
            )
        )
        case .botCheck: ProblemMessage(
            title: Phrase(ru: "YouTube просит подтвердить, что вы не робот", en: "YouTube wants to check you’re not a robot"),
            advice: Phrase(
                ru: "Подождите несколько минут и повторите. Чаще всего так бывает, когда включён VPN.",
                en: "Wait a few minutes and try again. This mostly happens when a VPN is on."
            )
        )

        case .unexpected: ProblemMessage(
            title: Phrase(ru: "Что-то пошло не так", en: "Something went wrong"),
            // Чаще всего это значит, что YouTube изменился, а yt-dlp ещё не обновился.
            advice: Phrase(
                ru: "Попробуйте ещё раз. Если не поможет, повторите завтра: приложение обновится само.",
                en: "Try again. If that doesn’t help, come back tomorrow: the app will update itself."
            )
        )
        }
    }
}
