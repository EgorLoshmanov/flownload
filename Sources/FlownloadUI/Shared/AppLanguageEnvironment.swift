import FlownloadCore
import SwiftUI

private nonisolated struct AppLanguageKey: EnvironmentKey {
    static let defaultValue = AppLanguage.preferred()
}

extension EnvironmentValues {
    /// Язык надписей. По умолчанию берётся из настроек Mac, в снимках экранов его можно подменить.
    public nonisolated var appLanguage: AppLanguage {
        get { self[AppLanguageKey.self] }
        set { self[AppLanguageKey.self] = newValue }
    }
}
