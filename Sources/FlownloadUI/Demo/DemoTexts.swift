import FlownloadCore

/// Названия выдуманных видео и сообщения об ошибках для учебного режима.
enum DemoTexts {
    static let ordinary = Phrase(
        ru: "Северное сияние над Кольским полуостровом: три ночи у костра",
        en: "Northern Lights over the Kola Peninsula: Three Nights by the Fire"
    )
    static let detailed = Phrase(ru: "Горы на рассвете. Полёт над перевалом в 8K", en: "Mountains at Dawn: Flying over the Pass in 8K")
    static let vertical = Phrase(ru: "Закат за 15 секунд 🌅 #shorts", en: "Sunset in 15 Seconds 🌅 #shorts")
    static let silent = Phrase(ru: "Туман над перевалом, съёмка без звука", en: "Fog over the Pass, Filmed without Sound")
    /// Ровно столько, сколько разрешает YouTube: 100 знаков.
    static let bare = Phrase(
        ru: "🎬🔥 САМОЕ ДЛИННОЕ НАЗВАНИЕ на канале: собираем походную кухню, варим кофе и чиним рюкзак 👨‍👩‍👧‍👦 ☕️🎒 #поход",
        en: "🎬🔥 THE LONGEST TITLE on this channel: building a camp kitchen, brewing coffee, mending a pack 👨‍👩‍👧‍👦 ☕️🎒"
    )

    static func message(for problem: Problem) -> ProblemMessage {
        switch problem {
        case .noLink:
            ProblemMessage(
                title: Phrase(ru: "Здесь нет ссылки", en: "There’s no link here"),
                advice: Phrase(ru: "Скопируйте адрес видео на YouTube и вставьте его.", en: "Copy the address of a YouTube video and paste it.")
            )
        case .otherSite:
            ProblemMessage(
                title: Phrase(ru: "Это ссылка на другой сайт", en: "This link leads to another site"),
                advice: Phrase(ru: "Скачать можно только видео с YouTube.", en: "Only YouTube videos can be downloaded.")
            )
        case .playlist:
            ProblemMessage(
                title: Phrase(ru: "Это ссылка на весь плейлист", en: "This link leads to a whole playlist"),
                advice: Phrase(ru: "Вставьте ссылку на одно видео из него.", en: "Paste a link to one video from it.")
            )
        case .notVideo:
            ProblemMessage(
                title: Phrase(ru: "По этой ссылке нет видео", en: "This link doesn’t lead to a video"),
                advice: Phrase(ru: "Откройте видео на YouTube и скопируйте его адрес.", en: "Open a video on YouTube and copy its address.")
            )
        case .unavailable:
            ProblemMessage(
                title: Phrase(ru: "Видео недоступно", en: "This video is unavailable"),
                advice: Phrase(ru: "Возможно, его удалили или в ссылке ошибка.", en: "It may have been removed, or the link is wrong.")
            )
        case .privateVideo:
            ProblemMessage(
                title: Phrase(ru: "Это закрытое видео", en: "This video is private"),
                advice: Phrase(ru: "Его видят только те, кому автор дал доступ.", en: "Only people the author has invited can watch it.")
            )
        case .ageRestricted:
            ProblemMessage(
                title: Phrase(ru: "Видео с возрастным ограничением", en: "This video is age-restricted"),
                advice: Phrase(ru: "Для него нужен вход в аккаунт, поэтому скачать его нельзя.", en: "It requires signing in, so it can’t be downloaded.")
            )
        case .membersOnly:
            ProblemMessage(
                title: Phrase(ru: "Видео для спонсоров канала", en: "This video is for channel members"),
                advice: Phrase(ru: "Для него нужна платная подписка, поэтому скачать его нельзя.", en: "It requires a paid membership, so it can’t be downloaded.")
            )
        case .paid:
            ProblemMessage(
                title: Phrase(ru: "Это платное видео", en: "This is a paid video"),
                advice: Phrase(ru: "Скачать можно только бесплатные видео.", en: "Only free videos can be downloaded.")
            )
        case .blockedInCountry:
            ProblemMessage(
                title: Phrase(ru: "Видео закрыто для вашей страны", en: "Not available in your country"),
                advice: Phrase(ru: "Так решил автор видео.", en: "That’s the author’s decision.")
            )
        case .live:
            ProblemMessage(
                title: Phrase(ru: "Эфир ещё не закончился", en: "The stream isn’t over yet"),
                advice: Phrase(ru: "Скачать его можно будет, когда он закончится.", en: "You can download it once it ends.")
            )
        case .noInternet:
            ProblemMessage(
                title: Phrase(ru: "Нет интернета", en: "No internet connection"),
                advice: Phrase(ru: "Проверьте подключение и повторите.", en: "Check your connection and try again.")
            )
        case .diskFull:
            ProblemMessage(
                title: Phrase(ru: "На диске не хватает места", en: "Not enough disk space"),
                advice: Phrase(ru: "Освободите место или выберите качество поменьше.", en: "Free up some space or choose a lower quality.")
            )
        case .folderUnavailable:
            ProblemMessage(
                title: Phrase(ru: "Папка недоступна", en: "The folder is unavailable"),
                advice: Phrase(ru: "Вернитесь назад и выберите другую папку.", en: "Go back and choose another folder.")
            )
        case .botCheck:
            ProblemMessage(
                title: Phrase(ru: "YouTube просит подтвердить, что вы не робот", en: "YouTube wants to make sure you’re not a robot"),
                advice: Phrase(ru: "Подождите несколько минут и повторите.", en: "Wait a few minutes and try again.")
            )
        case .unexpected:
            ProblemMessage(
                title: Phrase(ru: "Что-то пошло не так", en: "Something went wrong"),
                advice: Phrase(ru: "Попробуйте ещё раз.", en: "Please try again.")
            )
        }
    }
}
