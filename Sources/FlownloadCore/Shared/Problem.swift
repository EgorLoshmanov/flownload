/// Что могло пойти не так. Для каждого случая приложение показывает своё сообщение (Ф1 и Ф7 в SPEC.md).
public enum Problem: Error, Equatable, Hashable, Sendable {
    // Ссылка, признак 1.2
    /// В тексте нет ссылки.
    case noLink
    /// Ссылка ведёт на другой сайт.
    case otherSite
    /// Ссылка на целый плейлист.
    case playlist
    /// Страница YouTube, но не видео: канал, поиск, главная.
    case notVideo

    // Видео, признаки 7.1 и 7.2
    /// Ссылка неверная, видео удалено или недоступно по неизвестной причине.
    case unavailable
    case privateVideo
    case ageRestricted
    case membersOnly
    case paid
    /// Автор закрыл видео для этой страны.
    case blockedInCountry
    /// Прямой эфир или премьера, которые ещё не закончились.
    case live

    // Компьютер и сеть, признаки 7.3–7.5
    case noInternet
    case diskFull
    case folderUnavailable
    /// YouTube просит подтвердить, что вы не робот.
    case botCheck

    /// Всё остальное. Подробности нужны разработчику, а не человеку перед экраном.
    case unexpected(details: String)
}
