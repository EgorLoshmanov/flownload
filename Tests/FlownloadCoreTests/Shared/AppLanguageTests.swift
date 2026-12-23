import FlownloadCore
import Testing

/// Признак 11.1: на Mac с русским языком надписи русские, с любым другим — английские.
struct AppLanguageTests {
    @Test(arguments: [
        (["ru-RU"], AppLanguage.russian),
        (["ru"], .russian),
        (["en-US"], .english),
        (["de-DE"], .english),
        (["uk-UA", "de-DE"], .english),
        ([], .english),
    ])
    func followsTheLanguageOfTheMac(languages: [String], expected: AppLanguage) {
        #expect(AppLanguage.preferred(from: languages) == expected)
    }

    @Test("Из нескольких языков берётся первый, который знает приложение, как в самой macOS")
    func takesTheFirstLanguageTheAppKnows() {
        #expect(AppLanguage.preferred(from: ["en-GB", "ru-RU"]) == .english)
        #expect(AppLanguage.preferred(from: ["de-DE", "ru-RU"]) == .russian)
    }

    @Test func phraseIsShownInTheChosenLanguage() {
        let phrase = Phrase(ru: "Скачать", en: "Download")
        #expect(phrase.text(in: .russian) == "Скачать")
        #expect(phrase.text(in: .english) == "Download")
    }
}
