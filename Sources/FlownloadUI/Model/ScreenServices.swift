import FlownloadCore
import Foundation

/// Всё, что окну нужно от остального приложения и от macOS.
///
/// Модель экрана обращается наружу только через эти функции, поэтому в тестах и в учебном режиме любую из них можно подменить.
public struct ScreenServices {
    /// Узнаёт сведения о видео и скачивает его.
    public var video: any VideoService
    /// Находит в тексте ссылку на видео. Если её нет или она не подходит, бросает `Problem`.
    public var readLink: (String) throws -> VideoLink
    /// Что сказать человеку, когда что-то пошло не так.
    public var message: (Problem) -> ProblemMessage

    /// Папка, в которую сейчас сохраняются файлы.
    public var folder: () -> URL
    /// Предлагает выбрать другую папку вместо указанной. Если человек передумал, возвращает `nil`.
    public var askForFolder: @MainActor (URL) async -> URL?
    /// Запоминает выбранную папку.
    public var rememberFolder: (URL) -> Void
    /// Открывает папку с файлом и выделяет его.
    public var showInFinder: (URL) -> Void

    /// Новая версия приложения, если она вышла.
    public var newRelease: @MainActor () async -> AppRelease?
    /// Открывает страницу в браузере.
    public var openPage: (URL) -> Void

    /// Показывалось ли уже напоминание о правах.
    public var wasRightsReminderShown: () -> Bool
    /// Отмечает, что напоминание о правах показано.
    public var rememberRightsReminder: () -> Void

    public init(
        video: any VideoService,
        readLink: @escaping (String) throws -> VideoLink,
        message: @escaping (Problem) -> ProblemMessage,
        folder: @escaping () -> URL,
        askForFolder: @escaping @MainActor (URL) async -> URL?,
        rememberFolder: @escaping (URL) -> Void,
        showInFinder: @escaping (URL) -> Void,
        newRelease: @escaping @MainActor () async -> AppRelease?,
        openPage: @escaping (URL) -> Void,
        wasRightsReminderShown: @escaping () -> Bool,
        rememberRightsReminder: @escaping () -> Void
    ) {
        self.video = video
        self.readLink = readLink
        self.message = message
        self.folder = folder
        self.askForFolder = askForFolder
        self.rememberFolder = rememberFolder
        self.showInFinder = showInFinder
        self.newRelease = newRelease
        self.openPage = openPage
        self.wasRightsReminderShown = wasRightsReminderShown
        self.rememberRightsReminder = rememberRightsReminder
    }
}
