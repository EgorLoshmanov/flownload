import Foundation

/// Язык надписей в приложении.
public enum AppLanguage: String, CaseIterable, Sendable {
    case russian = "ru"
    case english = "en"

    /// Выбирает язык по списку языков из настроек Mac: первый, который знает приложение, иначе английский.
    /// Так же язык системных меню и окон выбирает сама macOS, поэтому надписи не смешиваются.
    public static func preferred(from identifiers: [String] = Locale.preferredLanguages) -> AppLanguage {
        for identifier in identifiers {
            if let code = Locale(identifier: identifier).language.languageCode?.identifier,
               let language = AppLanguage(rawValue: code) {
                return language
            }
        }
        return .english
    }
}
