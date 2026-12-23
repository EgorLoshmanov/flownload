import FlownloadCore

/// Надписи главного окна.
enum ScreenTexts {
    // Ссылка
    static let link = Phrase(ru: "Ссылка на видео", en: "Video link")
    static let invitation = Phrase(ru: "Вставьте ссылку на видео", en: "Paste a video link")
    static let whichLinks = Phrase(ru: "Подойдёт обычное видео или Shorts с YouTube.", en: "Regular YouTube videos and Shorts both work.")
    static let lookingUp = Phrase(ru: "Получаем сведения о видео…", en: "Getting video details…")

    // Карточка видео
    static let sound = Phrase(ru: "Звук", en: "Audio")
    static func choice(_ sound: SoundChoice) -> Phrase {
        switch sound {
        case .withSound: Phrase(ru: "Со звуком", en: "With Audio")
        case .withoutSound: Phrase(ru: "Без звука", en: "No Audio")
        case .soundOnly: Phrase(ru: "Только звук", en: "Audio Only")
        }
    }
    static let noSoundInVideo = Phrase(ru: "В этом видео нет звука", en: "This video has no audio")
    static let quality = Phrase(ru: "Качество", en: "Quality")
    static let approximateSize = Phrase(ru: "Примерный размер", en: "Approximate Size")
    static let unknownSize = Phrase(ru: "Размер неизвестен", en: "Size unknown")
    static let needsVLC = Phrase(
        ru: "QuickTime может не открыть видео в таком качестве. Тогда понадобится бесплатный проигрыватель VLC.",
        en: "QuickTime may not open videos of this quality. If it doesn’t, use the free VLC player."
    )
    static let convert = Phrase(ru: "Преобразовать для QuickTime", en: "Convert for QuickTime")
    static let convertTakesLonger = Phrase(ru: "Ждать придётся дольше", en: "This takes longer")
    static let folder = Phrase(ru: "Папка", en: "Folder")
    static let changeFolder = Phrase(ru: "Изменить…", en: "Change…")
    static let changeFolderSpoken = Phrase(ru: "Изменить папку", en: "Change folder")
    static let useFolder = Phrase(ru: "Выбрать", en: "Choose")
    static let download = Phrase(ru: "Скачать", en: "Download")

    // Загрузка и преобразование
    static let downloading = Phrase(ru: "Скачиваем", en: "Downloading")
    static let converting = Phrase(ru: "Преобразуем для QuickTime", en: "Converting for QuickTime")
    /// Название этапа. Если файл ещё нужно преобразовать, этапов два, и видно, какой идёт сейчас.
    static func step(_ stage: DownloadProgress.Stage, of request: DownloadRequest) -> Phrase {
        let name = stage == .downloading ? downloading : converting
        guard request.convertForQuickTime else { return name }
        let number = stage == .downloading ? 1 : 2
        return Phrase(ru: "Шаг \(number) из 2. \(name.ru)", en: "Step \(number) of 2: \(name.en)")
    }
    /// Что скачивается: «1080p60, со звуком» или «Только звук».
    static func chosen(_ request: DownloadRequest, in language: AppLanguage) -> String {
        let sound = choice(request.sound).text(in: language)
        guard let quality = request.quality?.label else { return sound }
        return "\(quality), \(sound.lowercased())"
    }
    static let fewSecondsLeft = Phrase(ru: "Осталось несколько секунд", en: "A few seconds left")
    static func timeLeft(_ time: String) -> Phrase { Phrase(ru: "Осталось \(time)", en: "\(time) left") }

    // Готовый файл
    static let finished = Phrase(ru: "Готово", en: "Done")
    static let showInFinder = Phrase(ru: "Показать в Finder", en: "Show in Finder")
    static let anotherQuality = Phrase(ru: "Скачать в другом качестве", en: "Download in Another Quality")

    // Кнопки, общие для разных состояний
    static let cancel = Phrase(ru: "Отменить", en: "Cancel")
    static let retry = Phrase(ru: "Повторить", en: "Try Again")
    static let back = Phrase(ru: "Назад", en: "Back")
    static let close = Phrase(ru: "Закрыть", en: "Close")

    // Напоминание о правах
    static let rightsTitle = Phrase(ru: "Скачивайте только то, на что у вас есть право", en: "Only download videos you have the right to")
    static let rightsDetails = Phrase(
        ru: "Например, свои видео, ролики со свободной лицензией или те, что разрешил скачать автор.",
        en: "For example, your own videos, freely licensed ones, or those the author lets you download."
    )
    static let understood = Phrase(ru: "Понятно", en: "Got It")

    // Новая версия
    static func newRelease(_ version: String) -> Phrase { Phrase(ru: "Вышла версия \(version)", en: "Version \(version) is available") }
    static let openReleasePage = Phrase(ru: "Открыть страницу", en: "Open Page")
}
