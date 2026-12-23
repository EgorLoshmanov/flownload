import FlownloadCore
import FlownloadUI
import Foundation
import Testing

/// Загрузка, преобразование, отмена и закрытие приложения. Признаки 4.2–4.4, 5.4 и 6.5.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DownloadTests {
    let screen = TestScreen()
    let file = URL(filePath: "/Users/test/Downloads/Видео (1080p).mp4")
    var model: ScreenModel { screen.model }
    var service: ObedientVideoService { screen.service }

    @Test("Служба получает всё, что выбрал человек")
    func passesTheChoiceToTheService() async throws {
        let video = VideoDetails.test()
        try await screen.show(video)
        model.quality = "2160p"
        model.sound = .withoutSound
        model.convertsForQuickTime = true

        try await screen.startDownload()

        let request = DownloadRequest(
            video: video, quality: video.qualities[2], sound: .withoutSound,
            convertForQuickTime: true, folder: URL(filePath: "/Users/test/Downloads")
        )
        #expect(service.downloads[0].question == request)
        #expect(model.stage == .downloading(request, nil))
        #expect(model.video == video)
    }

    @Test("Для «Только звук» качество не передаётся")
    func soundOnlyHasNoQuality() async throws {
        try await screen.show(.test())
        model.quality = "2160p"
        model.convertsForQuickTime = true
        model.sound = .soundOnly

        try await screen.startDownload()

        #expect(service.downloads[0].question.quality == nil)
        #expect(!service.downloads[0].question.convertForQuickTime)
    }

    // MARK: Одна загрузка за раз, признак 4.4

    @Test("Двойное нажатие «Скачать» начинает одну загрузку (4.4)")
    func doubleClickStartsOneDownload() async throws {
        try await screen.show(.test())
        model.download()
        model.download()
        try await screen.wait { !service.downloads.isEmpty }
        try await screen.settle()
        #expect(service.downloads.count == 1)
    }

    @Test("Пока идёт загрузка, вторую начать нельзя ни одним способом (4.4)")
    func secondDownloadCannotStart() async throws {
        try await screen.show(.test())
        try await screen.startDownload()
        #expect(!model.acceptsLink)

        model.paste("video:second")
        model.editLink("video:second")
        model.confirm()
        model.retry()
        model.chooseAgain()
        model.download()
        try await screen.settle()

        #expect(service.downloads.count == 1)
        #expect(service.lookups.count == 1)
        #expect(!service.downloads[0].isCancelled)
        #expect(model.linkText == "video:first")
        #expect(model.progress == nil)
        service.report(0.5)
        try await screen.wait { model.progress?.fraction == 0.5 }
    }

    // MARK: Ход загрузки, признаки 4.2 и 6.5

    @Test("Проценты в окне не откатываются назад (4.2)")
    func progressNeverGoesBack() async throws {
        try await screen.show(.test())
        try await screen.startDownload()
        var shown: [Double] = []
        for (step, fraction) in [0.1, 0.4, 0.2, 0.4, 0.7, 0.0, 1.0].enumerated() {
            service.report(fraction, secondsLeft: step)
            try await screen.wait { model.progress?.secondsLeft == step }
            shown.append(try #require(model.progress?.fraction))
        }
        #expect(shown == [0.1, 0.4, 0.4, 0.4, 0.7, 0.7, 1.0])
    }

    @Test("Невозможные доли не ломают полосу", arguments: [(-0.5, 0.0), (1.7, 1.0), (.nan, 0.0), (.infinity, 1.0)])
    func impossibleFractionsAreCorrected(fraction: Double, expected: Double) async throws {
        try await screen.show(.test())
        try await screen.startDownload()
        service.report(fraction)
        try await screen.wait { model.progress != nil }
        #expect(model.progress?.fraction == expected)
    }

    @Test("Преобразование — отдельный этап: проценты начинаются заново, а опоздавшие сообщения о скачивании не возвращают его")
    func convertingIsASeparateStage() async throws {
        try await screen.show(.test())
        try await screen.startDownload()
        service.report(1)
        try await screen.wait { model.progress?.fraction == 1 }

        service.report(0.1, stage: .converting)
        try await screen.wait { model.progress == DownloadProgress(stage: .converting, fraction: 0.1, secondsLeft: nil) }

        service.report(1)
        try await screen.settle()
        #expect(model.progress == DownloadProgress(stage: .converting, fraction: 0.1, secondsLeft: nil))
    }

    // MARK: Готово, признак 5.4

    @Test("Готовый файл можно показать в Finder, а видео — скачать в другом качестве (5.4)")
    func finishedDownload() async throws {
        try await screen.show(.test())
        model.quality = "360p"
        try await screen.startDownload()
        service.downloads[0].answer(.success(file))
        try await screen.wait { model.finishedFile == file }
        #expect(model.acceptsLink)

        model.showInFinder()
        #expect(screen.filesShown == [file])

        model.chooseAgain()
        #expect(model.stage == .choosing(.test()))
        #expect(model.quality == "360p")
        model.quality = "2160p"
        try await screen.startDownload()
        #expect(service.downloads[1].question.quality?.id == "2160p")
    }

    @Test("После готового файла можно сразу вставить новую ссылку")
    func newLinkAfterTheFinishedFile() async throws {
        try await screen.show(.test("first"))
        try await screen.startDownload()
        service.downloads[0].answer(.success(file))
        try await screen.wait { model.finishedFile != nil }
        try await screen.show(.test("second"))
        #expect(model.video == .test("second"))
    }

    // MARK: Отмена, признак 4.3

    @Test("После отмены снова видна карточка с тем же выбором, а поздний ответ ничего не меняет", arguments: [
        Result<URL, any Error>.success(URL(filePath: "/Users/test/Downloads/Поздно.mp4")),
        .failure(CancellationError()), .failure(Problem.noInternet),
    ])
    func downloadCanBeCancelled(late: Result<URL, any Error>) async throws {
        try await screen.show(.test())
        model.quality = "2160p"
        model.convertsForQuickTime = true
        try await screen.startDownload()
        service.report(0.3)
        try await screen.wait { model.progress?.fraction == 0.3 }

        model.cancel()

        #expect(model.stage == .choosing(.test()))
        #expect(model.quality == "2160p")
        #expect(model.convertsForQuickTime)
        try await screen.wait { service.downloads[0].isCancelled }
        service.report(0.9)
        service.downloads[0].answer(late)
        try await screen.settle()
        #expect(model.stage == .choosing(.test()))
    }

    @Test("Новая загрузка начинается, только когда отменённая всё за собой убрала")
    func nextDownloadWaitsForCleaning() async throws {
        try await screen.show(.test())
        try await screen.startDownload()
        model.cancel()
        try await screen.wait { service.downloads[0].isCancelled }

        model.download()
        try await screen.settle()
        #expect(service.downloads.count == 1, "Отменённая загрузка ещё убирает временные файлы")
        #expect(model.progress == nil)

        service.report(0.8, download: 0)
        service.downloads[0].answer(.failure(CancellationError()))
        try await screen.wait { service.downloads.count == 2 }
        #expect(model.progress == nil, "Ход отменённой загрузки не попадает в новую")
        service.downloads[1].answer(.success(file))
        try await screen.wait { model.finishedFile == file }
    }

    @Test("Загрузку, которая ещё ждёт своей очереди, тоже можно отменить")
    func waitingDownloadCanBeCancelled() async throws {
        try await screen.show(.test())
        try await screen.startDownload()
        model.cancel()
        model.download()
        model.cancel()
        service.downloads[0].answer(.failure(CancellationError()))
        try await screen.settle()
        #expect(service.downloads.count == 1)
        #expect(model.stage == .choosing(.test()))
    }

    // MARK: Закрытие приложения, признак 4.3

    @Test("Перед закрытием приложение отменяет загрузку и ждёт, пока всё убрано (4.3)")
    func shutDownWaitsForCleaning() async throws {
        try await screen.show(.test())
        try await screen.startDownload()

        var isDone = false
        let closing = Task { await model.shutDown(); isDone = true }
        try await screen.wait { service.downloads[0].isCancelled }
        try await screen.settle()
        #expect(!isDone, "Временные файлы ещё не убраны")

        service.downloads[0].answer(.failure(CancellationError()))
        await closing.value
        #expect(isDone)
    }

    @Test("Перед закрытием приложение дожидается и запросов сведений, даже давно отменённых")
    func shutDownWaitsForLookups() async throws {
        model.paste("video:first")
        try await screen.wait { service.lookups.count == 1 }
        model.paste("video:second")
        try await screen.wait { service.lookups.count == 2 }

        var isDone = false
        let closing = Task { await model.shutDown(); isDone = true }
        try await screen.wait { service.lookups[1].isCancelled }
        service.lookups[1].answer(.failure(CancellationError()))
        try await screen.settle()
        #expect(!isDone, "Первый запрос ещё не закончился")

        service.lookups[0].answer(.failure(CancellationError()))
        await closing.value
        #expect(isDone)
    }

    @Test("Когда приложение закрывается, ничего нового не начинается")
    func nothingStartsAfterShutDown() async throws {
        try await screen.show(.test())
        await model.shutDown()
        model.download()
        model.paste("video:second")
        try await screen.settle()
        #expect(service.downloads.isEmpty)
        #expect(service.lookups.count == 1)
    }

    @Test("Если ничего не идёт, приложение закрывается сразу")
    func shutDownWithNothingRunning() async {
        await model.shutDown()
    }
}

extension ScreenModel {
    var progress: DownloadProgress? {
        if case .downloading(_, let progress) = stage { progress } else { nil }
    }

    var finishedFile: URL? {
        if case .finished(_, let file) = stage { file } else { nil }
    }
}
