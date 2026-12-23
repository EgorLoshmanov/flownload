import FlownloadCore
import FlownloadUI
import Foundation
import Testing

/// Карточка видео: качество, звук, предупреждение о VLC и папка. Признаки 2.4, 5.1 и 6.2.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ChoiceTests {
    let screen = TestScreen()
    var model: ScreenModel { screen.model }
    var service: ObedientVideoService { screen.service }

    @Test("Сначала выбрано качество, которое предложила служба, и видео со звуком (2.4)")
    func startsWithTheSuggestedChoice() async throws {
        try await screen.show(.test())
        #expect(model.quality == "1080p")
        #expect(model.selectedQuality?.lines == 1080)
        #expect(model.sound == .withSound)
        #expect(model.availableSounds == [.withSound, .withoutSound, .soundOnly])
        #expect(!model.convertsForQuickTime)
        #expect(model.canDownload)
    }

    @Test("Если служба не подсказала качество или подсказала несуществующее, выбрано лучшее", arguments: [nil, "720p"])
    func fallsBackToTheBestQuality(preselected: String?) async throws {
        try await screen.show(.test(preselected: preselected))
        #expect(model.quality == "2160p")
    }

    @Test("Снять выбор качества или выбрать несуществующее нельзя", arguments: [nil, "720p"])
    func qualityCannotBeCleared(quality: String?) async throws {
        try await screen.show(.test())
        model.quality = quality
        #expect(model.quality == "1080p")
    }

    // MARK: Предупреждение о VLC, признак 6.2

    @Test("Предупреждение о VLC и галочка есть только у качеств, которые QuickTime не открывает (6.2)")
    func warnsOnlyWhenQuickTimeCannotOpenTheFile() async throws {
        try await screen.show(.test())
        for (quality, needsVLC) in [("360p", false), ("1080p", false), ("2160p", true)] {
            model.quality = quality
            #expect(model.needsVLC == needsVLC, "Качество \(quality)")
        }
    }

    @Test("Решает пометка службы, а не число строк")
    func trustsTheServiceNotTheNumberOfLines() async throws {
        try await screen.show(.test(qualities: [
            .test("480p", lines: 480, quickTime: false),
            .test("1440p", lines: 1440, quickTime: true),
        ]))
        model.quality = "480p"
        #expect(model.needsVLC)
        model.quality = "1440p"
        #expect(!model.needsVLC)
    }

    @Test("Предупреждение нужно, только если сохраняется картинка")
    func soundOnlyNeedsNoWarning() async throws {
        try await screen.show(.test())
        model.quality = "2160p"
        #expect(model.needsVLC)
        model.sound = .withoutSound
        #expect(model.needsVLC)
        model.sound = .soundOnly
        #expect(!model.needsVLC)
    }

    @Test("Галочка действует, только пока видна")
    func hiddenCheckboxDoesNotConvert() async throws {
        try await screen.show(.test())
        model.quality = "2160p"
        model.convertsForQuickTime = true
        model.quality = "1080p"

        try await screen.startDownload()

        #expect(!service.downloads[0].question.convertForQuickTime)
    }

    // MARK: Звук

    @Test("Размер зависит от выбранного звука")
    func sizeFollowsTheSoundChoice() async throws {
        let video = VideoDetails.test()
        try await screen.show(video)
        #expect(model.bytes(for: video.qualities[1]) == 42_000_000)
        model.sound = .withoutSound
        #expect(model.bytes(for: video.qualities[1]) == 40_000_000)
        model.sound = .soundOnly
        #expect(model.bytes(for: nil) == 2_000_000)
    }

    @Test("Неизвестный размер остаётся неизвестным")
    func unknownSizeStaysUnknown() async throws {
        let video = VideoDetails.test(qualities: [.test("1080p", lines: 1080, bytes: nil)])
        try await screen.show(video)
        #expect(model.bytes(for: video.qualities[0]) == nil)
    }

    @Test("Если у видео нет звука, сохранить можно только картинку")
    func videoWithoutSound() async throws {
        try await screen.show(.test(audio: nil, audioBytes: nil))
        #expect(model.availableSounds == [.withoutSound])
        #expect(model.sound == .withoutSound)

        model.sound = .soundOnly
        #expect(model.sound == .withoutSound, "Недоступный вариант выбрать нельзя")

        try await screen.startDownload()
        #expect(service.downloads[0].question.sound == .withoutSound)
        #expect(service.downloads[0].question.quality?.id == "1080p")
    }

    @Test("Если у видео есть только звук, качество выбирать не из чего")
    func videoWithSoundOnly() async throws {
        try await screen.show(.test(qualities: [], preselected: nil))
        #expect(model.availableSounds == [.soundOnly])
        #expect(model.sound == .soundOnly)
        #expect(model.canDownload)
    }

    @Test("Если скачивать нечего, кнопка недоступна")
    func nothingToDownload() async throws {
        try await screen.show(.test(qualities: [], preselected: nil, audio: nil, audioBytes: nil))
        #expect(!model.canDownload)
        model.download()
        try await screen.settle()
        #expect(service.downloads.isEmpty)
    }

    @Test("Для нового видео всё выбирается заново")
    func newVideoResetsTheChoice() async throws {
        try await screen.show(.test("first"))
        model.quality = "2160p"
        model.sound = .withoutSound
        model.convertsForQuickTime = true

        try await screen.show(.test("second"))

        #expect(model.quality == "1080p")
        #expect(model.sound == .withSound)
        #expect(!model.convertsForQuickTime)
    }

    // MARK: Папка, признак 5.1

    @Test("Выбранная папка запоминается, и файл скачивается в неё (5.1)")
    func folderCanBeChanged() async throws {
        let movies = URL(filePath: "/Users/test/Movies")
        try await screen.show(.test())
        #expect(model.folder.path == "/Users/test/Downloads")

        screen.nextFolder = movies
        await model.changeFolder()

        #expect(model.folder == movies)
        #expect(screen.folder == movies)
        try await screen.startDownload()
        #expect(service.downloads[0].question.folder == movies)
    }

    @Test("Если человек передумал, папка прежняя")
    func folderStaysWhenThePersonChangesTheirMind() async throws {
        try await screen.show(.test())
        await model.changeFolder()
        #expect(model.folder.path == "/Users/test/Downloads")
        #expect(screen.folder.path == "/Users/test/Downloads")
    }
}
