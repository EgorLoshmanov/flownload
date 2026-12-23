import FlownloadCore
import Foundation
import Testing

/// Признаки 5.2 и 5.3: имя состоит из названия и качества, и его примет любой диск.
struct FileNameTests {
    private func name(_ title: String, quality: String? = "1080p", fileExtension: String = "mp4") -> String {
        FileName.make(title: title, videoID: "SkVqJ1SGeL0", quality: quality, fileExtension: fileExtension)
    }

    @Test func consistsOfTitleAndQuality() {
        #expect(name("Название") == "Название (1080p).mp4")
        #expect(name("Название", quality: nil, fileExtension: "m4a") == "Название.m4a")
    }

    @Test("Знаки, которые нельзя оставить, заменяются красиво", arguments: [
        ("AC/DC: Live 12:30", "AC-DC - Live 12-30"),
        ("Snow: Masterton NZ 15/08/2011", "Snow - Masterton NZ 15-08-2011"),
        ("FREE STOCK VIDEO 4K | Roasted Coffee Beans falling.", "FREE STOCK VIDEO 4K - Roasted Coffee Beans falling."),
        ("Песня /Группа", "Песня - Группа"),
        ("C:\\Windows", "C-Windows"),
        ("https://example.com", "https-example.com"),
        ("/Название: ", "Название"),
        ("Кто такой \"Шурик\"?", "Кто такой 'Шурик'"),
        ("M*A*S*H", "MASH"),
        ("<<Новое>>", "Новое"),
    ])
    func replacesForbiddenCharacters(title: String, expected: String) {
        #expect(name(title) == "\(expected) (1080p).mp4")
    }

    @Test("Лишние пробелы, переводы строк и точки в начале убираются", arguments: [
        ("  Много   пробелов\t и\r\nстрок\u{2028}\u{A0} ", "Много пробелов и строк"),
        (".скрытый", "скрытый"),
        (" . ..NET", "NET"),
        ("?.hidden", "hidden"),
        ("Ждите...", "Ждите..."),
        ("-5 градусов", "-5 градусов"),
    ])
    func removesExtraSpacesAndLeadingDots(title: String, expected: String) {
        #expect(name(title) == "\(expected) (1080p).mp4")
    }

    @Test("Управляющие и невидимые знаки убираются", arguments: [
        "\u{0}", "\u{1}", "\u{7F}", "\u{9F}", "\u{AD}", "\u{34F}", "\u{180E}", "\u{200B}", "\u{200C}", "\u{200D}", "\u{200E}",
        "\u{202E}", "\u{2060}", "\u{2066}", "\u{3164}", "\u{FEFF}", "\u{E0041}", "\u{FFFF}",
    ])
    func removesInvisibleCharacters(sign: String) {
        #expect(Array(name("\(sign)Ко\(sign)т\(sign)").utf8) == Array("Кот (1080p).mp4".utf8))
    }

    @Test("Эмодзи и любые языки остаются как есть", arguments: [
        "EPIC Volcano 🤯 🌋", "Семья 👨‍👩‍👧‍👦", "Флаги 🇩🇪 и 🏴󠁧󠁢󠁥󠁮󠁧󠁿", "Привет 👋🏽 1️⃣ ❤️ ©️",
        "Ёлка и йод", "Ёлка и йод".decomposedStringWithCanonicalMapping, "Käsespätzle", "Tiếng Việt",
        "漢字とカタカナ：「テスト」", "한국어", "ภาษาไทยที่นี่", "می\u{200C}خواهم", "क्\u{200D}ष हिन्दी", "ന്\u{200D} മലയാളം", "עִבְרִית", "العربية",
    ])
    func keepsEmojiAndLanguages(title: String) {
        // Сравниваем байты: строки, в которых «й» записана по-разному, Swift считает равными.
        #expect(Array(name(title).utf8) == Array("\(title) (1080p).mp4".utf8))
    }

    @Test("Если от названия ничего не осталось, вместо него берётся код видео", arguments: [
        "", "   ", "...", "???", "/", " : | ", "\n", "\u{200B}\u{FEFF}", "\u{3164}", "\u{2800}", "\u{200D}",
        "a" + String(repeating: "\u{301}", count: 1000),
    ])
    func fallsBackToTheVideoID(title: String) {
        #expect(name(title) == "SkVqJ1SGeL0 (1080p).mp4")
        #expect(name(title, quality: nil, fileExtension: "m4a") == "SkVqJ1SGeL0.m4a")
    }

    @Test("Запрещённые знаки не проходят, даже если прячутся среди других", arguments: ["/", ":", "\\", "|", "?", "*", "\"", "<", ">"])
    func forbiddenCharactersCannotHide(sign: String) {
        let titles = [
            "a\(sign)b", "a\(sign)\u{338}b", "a\(sign)\u{FE0F}\u{20E3}b", "a\u{600}\(sign)b", "a\(sign)\u{200B}\u{338}b", "a\u{200D}\(sign)\u{200D}b",
        ]
        for title in titles {
            let name = name(title)
            #expect(name.unicodeScalars.first == "a" && name.hasSuffix("b (1080p).mp4"), "название \(title.debugDescription)")
            #expect(!name.unicodeScalars.contains(Unicode.Scalar(sign)!), "название \(title.debugDescription)")
        }
    }

    @Test("Точка в конце названия не сливается с расширением")
    func titleEndingWithADotHasNoDoubleDot() {
        #expect(name("Ждите...", quality: nil, fileExtension: "m4a") == "Ждите.m4a")
    }

    @Test("Самое длинное русское название на YouTube, 100 букв, остаётся целым")
    func keepsUsualTitlesWhole() {
        let title = String(repeating: "Щ", count: 100)
        #expect(name(title, quality: "2160p60 HDR") == "\(title) (2160p60 HDR).mp4")
    }

    @Test("Очень длинное название укорачивается по целым знакам, а качество и расширение остаются", arguments: [
        "a", "я", "й".decomposedStringWithCanonicalMapping, "漢", "각", "😀", "👨‍👩‍👧‍👦", "🏴󠁧󠁢󠁥󠁮󠁧󠁿",
    ])
    func shortensLongTitles(sign: String) {
        let ending = " (2160p60 HDR).mp4"

        let long = name(String(repeating: sign, count: 1000), quality: "2160p60 HDR")

        #expect(long.hasSuffix(ending))
        let kept = long.dropLast(ending.count)
        #expect(!kept.isEmpty)
        #expect(kept.allSatisfy { String($0) == sign })
        // Помещается вместе с номером, но ещё один знак уже не поместился бы.
        let longest = (long + " 999").utf8.count
        #expect(longest <= 255)
        #expect(longest + sign.utf8.count > 255)
    }

    @Test("После укорачивания в конце не остаётся пробел или дефис")
    func shortenedTitleEndsNeatly() {
        for length in 200...260 {
            let base = name(String(repeating: "a", count: length) + ": " + String(repeating: "b", count: 100)).replacing(" (1080p).mp4", with: "")
            #expect(base.last == "a" || base.last == "b", "длина \(length): \(base.suffix(5))")
        }
    }
}
