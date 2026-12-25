import FlownloadCore
import FlownloadUI
import Foundation
import TestSupport
import Testing

/// Окно с настоящими частями вместо подставных. Здесь проверяется то, для чего не нужны yt-dlp и ffmpeg.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct RealServicesTests {
    let temporary = try! TemporaryFolder()

    /// Запускает приложение заново: модель новая, а настройки остались на диске.
    private func launch() -> ScreenModel {
        ScreenModel(services: services())
    }

    private func services() -> ScreenServices {
        let defaults = UserDefaults(suiteName: temporary.url.appending(path: "settings").path)!
        return .real(video: ObedientVideoService(), defaults: defaults)
    }

    @Test("10.1. Напоминание о правах появляется при первом запуске и больше не показывается")
    func rightsReminder() {
        let first = launch()
        first.start()
        #expect(first.showsRightsReminder)

        let second = launch()
        second.start()
        #expect(!second.showsRightsReminder)
    }

    @Test("5.1. Без настройки файлы попадают в «Загрузки», а выбранная папка запоминается")
    func folder() {
        #expect(launch().folder == .downloadsDirectory)
        services().rememberFolder(temporary.url)
        #expect(launch().folder.path == temporary.url.path)
    }

    @Test("1.2, 7.1. Неподходящая ссылка объясняется настоящим сообщением", arguments: [
        ("https://www.youtube.com/playlist?list=PL6B3937A5D230E335", Problem.playlist),
        ("https://commons.wikimedia.org/wiki/File:Big_Buck_Bunny_4K.webm", .otherSite),
        ("просто текст", .noLink),
    ])
    func wrongLink(text: String, problem: Problem) {
        services().rememberRightsReminder()
        let model = launch()
        model.paste(text)
        guard case .failed(let failure) = model.stage else {
            Issue.record("Вместо сообщения на экране \(model.stage)")
            return
        }
        #expect(failure.problem == problem)
        #expect(failure.message == problem.message)
        #expect(model.acceptsLink)
    }

    @Test("9.2. Пока приложение не опубликовано, о новой версии спрашивать негде, и сообщения нет")
    func noReleaseYet() async {
        #expect(await services().newRelease() == nil)
    }
}
