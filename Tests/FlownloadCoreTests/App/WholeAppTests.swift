import FlownloadCore
import FlownloadUI
import Foundation
import TestSupport
import Testing

/// Приложение целиком: окно вместе с настоящими частями, от ссылки до файла.
/// yt-dlp и ffmpeg настоящие, а вместо YouTube свой сервер.
@MainActor
@Suite(.needsDownloadPrograms, .timeLimit(.minutes(1)))
struct WholeAppTests {
    /// Приложение, которое уже запускали: напоминание о правах показано, папка выбрана.
    private func launch(_ stand: DownloadStand) -> ScreenModel {
        let defaults = UserDefaults(suiteName: stand.temporary.url.appending(path: "app-settings").path)!
        let services = ScreenServices.real(video: stand.downloader, defaults: defaults)
        services.rememberRightsReminder()
        services.rememberFolder(stand.folder)
        let model = ScreenModel(services: services)
        model.start()
        return model
    }

    /// Вставляет ссылку и ждёт карточку видео.
    private func open(_ text: String, in model: ScreenModel) async throws -> VideoDetails {
        model.paste(text)
        try await wait { if case .lookingUp = model.stage { false } else { true } }
        guard case .choosing(let video) = model.stage else { throw Unexpected(stage: model.stage) }
        return video
    }

    /// Ждёт, пока загрузка закончится, и возвращает готовый файл.
    private func finish(_ model: ScreenModel) async throws -> URL {
        try await wait { if case .downloading = model.stage { false } else { true } }
        guard case .finished(_, let file) = model.stage else { throw Unexpected(stage: model.stage) }
        return file
    }

    /// Ждёт, пока окно не изменится. Если этого не случится, тест остановится по времени.
    private func wait(until isReady: () -> Bool) async throws {
        while !isReady() { try await Task.sleep(for: .milliseconds(10)) }
    }

    private struct Unexpected: Error {
        let stage: ScreenModel.Stage
    }

    @Test("1.1, 2.4, 4.1, 5.1, 5.2, 7.1. От ссылки до файла. Во второй раз файл получает номер")
    func fromLinkToFile() async throws {
        let stand = try await DownloadStand([.fullHD, .fourK, .aac])
        let model = launch(stand)

        // Ошибка не мешает сразу вставить другую ссылку.
        model.paste("https://www.youtube.com/playlist?list=PL6B3937A5D230E335")
        guard case .failed(let failure) = model.stage else { throw Unexpected(stage: model.stage) }
        #expect(failure.problem == .playlist)

        let video = try await open("Смотри: https://youtu.be/SkVqJ1SGeL0?t=60", in: model)
        #expect(video.title == DownloadStand.title)
        #expect(video.qualities.map(\.label) == ["1080p", "2160p"])
        #expect(model.selectedQuality?.label == "1080p")
        #expect(model.folder.path == stand.folder.path)

        model.download()
        #expect(!model.acceptsLink && !model.canDownload, "4.4. Пока идёт загрузка, вторую начать нельзя")
        let first = try await finish(model)
        model.chooseAgain()
        model.download()
        let second = try await finish(model)

        let name = FileName.make(title: DownloadStand.title, videoID: "SkVqJ1SGeL0", quality: "1080p", fileExtension: "mp4")
        #expect(first.lastPathComponent == name)
        #expect(second.lastPathComponent == name.replacing(".mp4", with: " 2.mp4"))
        #expect(stand.saved == [first, second].map(\.lastPathComponent).sorted())
        #expect(try await packets("v", of: first) == packets("v", of: ServedFormat.fullHD.url))
        try await stand.expectNothingLeft()
    }

    @Test("4.3. Если закрыть приложение посреди загрузки, не остаётся ни файлов, ни программ")
    func quittingDuringADownload() async throws {
        let stand = try await DownloadStand([.fullHD, .aac]) { _, _ in .silence(after: 5000) }
        let model = launch(stand)
        _ = try await open("https://www.youtube.com/watch?v=SkVqJ1SGeL0", in: model)
        model.download()
        try await wait { if case .downloading(_, let progress?) = model.stage { progress.fraction > 0 } else { false } }

        let start = ContinuousClock.now
        await model.shutDown()

        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(stand.saved == [])
        try await stand.expectNothingLeft()
        #expect(!model.acceptsLink)
    }

    @Test("4.3. Если закрыть приложение, пока оно узнаёт о видео, программы тоже останавливаются")
    func quittingDuringALookup() async throws {
        let stand = try await DownloadStand([.fullHD, .aac], question: "touch asked; sleep 60")
        let model = launch(stand)
        model.paste("https://www.youtube.com/watch?v=SkVqJ1SGeL0")
        let asked = stand.temporary.url.appending(path: "asked").path
        try await wait { FileManager.default.fileExists(atPath: asked) }

        let start = ContinuousClock.now
        await model.shutDown()

        #expect(ContinuousClock.now - start < .seconds(5))
        try await stand.expectNothingLeft()
    }
}
