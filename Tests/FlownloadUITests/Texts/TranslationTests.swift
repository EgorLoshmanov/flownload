import Foundation
import TestSupport
import Testing

/// Признак 11.2: непереведённых надписей нет.
///
/// Каждая надпись в коде записана как `Phrase(ru: "…", en: "…")`, поэтому оба перевода есть всегда.
/// Эти тесты следят, что перевод настоящий и что никто не вписал надпись в окно напрямую.
struct TranslationTests {
    static let files = ProjectPaths.swiftFiles(in: ProjectPaths.sources)

    @Test func everyPhraseIsTranslated() throws {
        let phrase = /Phrase\(\s*ru:\s*"((?:[^"\\]|\\.)*)",\s*en:\s*"((?:[^"\\]|\\.)*)"/
        var checked = 0
        for file in Self.files {
            for match in try String(contentsOf: file, encoding: .utf8).matches(of: phrase) {
                let (russian, english) = (String(match.1), String(match.2))
                checked += 1
                #expect(russian.contains(/[а-яёА-ЯЁ]/), "\(file.lastPathComponent): нет русского текста в «\(russian)»")
                #expect(!english.contains(/[а-яёА-ЯЁ]/), "\(file.lastPathComponent): русские буквы в «\(english)»")
                #expect(!english.isEmpty, "\(file.lastPathComponent): нет перевода для «\(russian)»")
            }
        }
        #expect(checked > 0)
    }

    @Test("В окнах нет надписей, вписанных в обход перевода")
    func windowsUseOnlyPhrases() throws {
        let literal = /\b(?:Text|Button|Label|Toggle|Picker|TextField|Section|Menu|Link|LabeledContent|GroupBox)\(\s*"((?:[^"\\]|\\.)+)"/
        for file in Self.files {
            for match in try String(contentsOf: file, encoding: .utf8).matches(of: literal) where match.1 != "Flownload" {
                Issue.record("\(file.lastPathComponent): надпись «\(match.1)» нужно записать как Phrase")
            }
        }
    }
}
