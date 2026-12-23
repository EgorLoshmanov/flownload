/// Надпись на двух языках. Все тексты приложения записываются так, поэтому забыть перевод нельзя.
public struct Phrase: Equatable, Hashable, Sendable {
    public let ru: String
    public let en: String

    public init(ru: String, en: String) {
        self.ru = ru
        self.en = en
    }

    public func text(in language: AppLanguage) -> String {
        switch language {
        case .russian: ru
        case .english: en
        }
    }
}
