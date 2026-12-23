import FlownloadCore
@testable import FlownloadUI
import Testing

/// Размеры, длительность, проценты и время записаны так, как принято в языке приложения, а не в настройках Mac.
@MainActor
struct FormatsTests {
    /// Неразрывные пробелы заменены обычными, чтобы ожидания было легко читать.
    func plain(_ text: String) -> String {
        text.replacing(/[\u{00A0}\u{202F}]/, with: " ")
    }

    @Test("Размер примерный, поэтому у больших файлов нет лишних цифр", arguments: [
        (Int64(512_000), "512 кБ", "512 kB"),
        (3_000_000, "3 МБ", "3 MB"),
        (48_200_000, "48,2 МБ", "48.2 MB"),
        (99_940_000, "99,9 МБ", "99.9 MB"),
        (99_960_000, "100 МБ", "100 MB"),
        (164_700_000, "165 МБ", "165 MB"),
        (999_400_000, "999 МБ", "999 MB"),
        (999_600_000, "1 ГБ", "1 GB"),
        (1_208_400_000, "1,2 ГБ", "1.2 GB"),
        (2_798_400_000, "2,8 ГБ", "2.8 GB"),
    ])
    func size(bytes: Int64, russian: String, english: String) {
        #expect(plain(Formats.size(bytes, in: .russian)) == russian)
        #expect(plain(Formats.size(bytes, in: .english)) == english)
    }

    @Test(arguments: [(0, "0:00"), (9, "0:09"), (150, "2:30"), (3599, "59:59"), (3600, "1:00:00"), (4228, "1:10:28"), (36_000, "10:00:00")])
    func duration(seconds: Int, expected: String) {
        #expect(Formats.duration(seconds) == expected)
    }

    @Test("VoiceOver читает длительность словами")
    func spokenDuration() {
        #expect(plain(Formats.spokenDuration(150, in: .russian)) == "2 минуты 30 секунд")
        #expect(plain(Formats.spokenDuration(150, in: .english)) == "2 minutes, 30 seconds")
        #expect(plain(Formats.spokenDuration(3661, in: .russian)) == "1 час, 1 минута, 1 секунда")
    }

    @Test("100 % видно, только когда всё скачано", arguments: [
        (0.0, "0 %", "0%"), (0.45, "45 %", "45%"), (0.29, "29 %", "29%"), (0.999, "99 %", "99%"), (1.0, "100 %", "100%"),
    ])
    func percent(fraction: Double, russian: String, english: String) {
        #expect(plain(Formats.percent(fraction, in: .russian)) == russian)
        #expect(plain(Formats.percent(fraction, in: .english)) == english)
    }

    @Test("Оставшееся время округлено, чтобы не мелькало", arguments: [
        (0, "Осталось несколько секунд", "A few seconds left"),
        (9, "Осталось несколько секунд", "A few seconds left"),
        (11, "Осталось 20 с", "20 sec left"),
        (40, "Осталось 40 с", "40 sec left"),
        (55, "Осталось 1 мин", "1 min left"),
        (80, "Осталось 1 мин", "1 min left"),
        (119, "Осталось 2 мин", "2 min left"),
        (3580, "Осталось 1 ч", "1 hr left"),
        (3900, "Осталось 1 ч 5 мин", "1 hr, 5 min left"),
        (90_000, "Осталось 25 ч", "25 hr left"),
    ])
    func timeLeft(seconds: Int, russian: String, english: String) {
        #expect(plain(Formats.timeLeft(seconds, in: .russian)) == russian)
        #expect(plain(Formats.timeLeft(seconds, in: .english)) == english)
    }

    @Test("Невозможные значения не ломают надпись")
    func impossibleValues() {
        #expect(plain(Formats.timeLeft(-5, in: .russian)) == "Осталось несколько секунд")
        #expect(Formats.duration(-1) == "0:00")
    }
}
