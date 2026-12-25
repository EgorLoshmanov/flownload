import FlownloadCore
import Testing

/// Ф7: сообщения написаны простыми словами и подсказывают, что делать.
struct ProblemMessageTests {
    static let all: [Problem] = [
        .noLink, .otherSite, .playlist, .notVideo, .unavailable, .privateVideo, .ageRestricted, .membersOnly, .paid,
        .blockedInCountry, .live, .noInternet, .diskFull, .folderUnavailable, .botCheck, .unexpected(details: "KeyError: 'x'"),
    ]

    @Test("Ф7, 1.2. В каждом случае сказано, что случилось и что делать, на обоих языках", arguments: all, AppLanguage.allCases)
    func explains(problem: Problem, language: AppLanguage) {
        let title = problem.message.title.text(in: language)
        let advice = problem.message.advice.text(in: language)

        // Заголовок помещается в две строки, совет — в три.
        #expect(5...50 ~= title.count && !title.hasSuffix("."))
        #expect(15...130 ~= advice.count && advice.hasSuffix("."))
        #expect((title + advice).contains(/[а-яё]/.ignoresCase()) == (language == .russian))
    }

    @Test("Ф7. В сообщениях нет слов для разработчика", arguments: all)
    func isPlain(problem: Problem) {
        let message = problem.message
        let text = [message.title.ru, message.title.en, message.advice.ru, message.advice.en].joined(separator: " ")

        #expect(!text.contains(/yt-dlp|ffmpeg|http|errno|keyerror|ошибка|код|format|url/.ignoresCase()))
    }

    @Test("Ф7. У каждого случая своё сообщение")
    func areDifferent() {
        #expect(Set(Self.all.map(\.message.title)).count == Self.all.count)
        #expect(Set(Self.all.map(\.message.advice)).count == Self.all.count)
    }
}
