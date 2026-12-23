import Foundation

/// Выпущенная версия приложения.
public struct AppRelease: Equatable, Sendable {
    /// Номер версии, например «1.2.0».
    public let version: String
    /// Страница, с которой её можно скачать.
    public let page: URL

    public init(version: String, page: URL) {
        self.version = version
        self.page = page
    }
}
