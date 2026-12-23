import FlownloadCore
import FlownloadUI
import Foundation
import Testing

/// Ошибки и повтор, Ф7.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct FailureTests {
    let screen = TestScreen()
    var model: ScreenModel { screen.model }
    var service: ObedientVideoService { screen.service }

    func failLookup(_ error: any Error) async throws {
        let count = service.lookups.count
        model.paste("video:first")
        try await screen.wait { service.lookups.count == count + 1 }
        service.lookups[count].answer(.failure(error))
        try await screen.wait { model.failure != nil }
    }

    func failDownload(_ error: any Error) async throws {
        try await screen.show(.test())
        try await screen.startDownload()
        service.downloads[0].answer(.failure(error))
        try await screen.wait { model.failure != nil }
    }

    @Test("Если сведения получить не удалось, видно почему, и запрос можно повторить")
    func lookupFailureCanBeRetried() async throws {
        try await failLookup(Problem.noInternet)
        #expect(model.failure?.problem == .noInternet)
        #expect(model.failure?.message == TestScreen.message(for: .noInternet))
        #expect(model.failure?.canRetry == true)
        #expect(model.video == nil)

        model.retry()

        #expect(model.stage == .lookingUp(VideoLink(videoID: "first")))
        try await screen.wait { service.lookups.count == 2 }
        service.lookups[1].answer(.success(.test("first")))
        try await screen.wait { model.stage == .choosing(.test("first")) }
    }

    @Test("Если загрузка не удалась, «Повторить» начинает её с тем же выбором")
    func downloadFailureCanBeRetried() async throws {
        try await failDownload(Problem.diskFull)
        #expect(model.failure?.problem == .diskFull)
        #expect(model.failure?.canRetry == true)
        #expect(model.video == .test())

        model.retry()

        try await screen.wait { service.downloads.count == 2 }
        #expect(service.downloads[1].question == service.downloads[0].question)
        #expect(model.stage == .downloading(service.downloads[0].question, nil))
    }

    @Test("После неудачной загрузки можно вернуться к карточке и выбрать другое качество или папку")
    func canChooseAgainAfterDownloadFailure() async throws {
        try await failDownload(Problem.folderUnavailable)
        model.chooseAgain()
        #expect(model.stage == .choosing(.test()))
        #expect(model.quality == "1080p")
    }

    @Test("Двойное нажатие «Повторить» начинает одну загрузку")
    func doubleRetryStartsOneDownload() async throws {
        try await failDownload(Problem.noInternet)
        model.retry()
        model.retry()
        try await screen.wait { service.downloads.count == 2 }
        try await screen.settle()
        #expect(service.downloads.count == 2)
    }

    @Test("«Повторить» есть только там, где со временем может получиться", arguments: [
        (Problem.noInternet, true), (.botCheck, true), (.live, true), (.unexpected(details: "сбой"), true),
        (.unavailable, false), (.privateVideo, false), (.ageRestricted, false), (.membersOnly, false),
        (.paid, false), (.blockedInCountry, false),
    ])
    func retryIsOfferedOnlyWhenItMakesSense(problem: Problem, canRetry: Bool) async throws {
        try await failLookup(problem)
        #expect(model.failure?.canRetry == canRetry)

        if !canRetry {
            model.retry()
            try await screen.settle()
            #expect(service.lookups.count == 1)
        }
    }

    @Test("После ошибки можно сразу вставить другую ссылку")
    func newLinkAfterFailure() async throws {
        try await failLookup(Problem.privateVideo)
        #expect(model.acceptsLink)
        try await screen.show(.test("second"))
        #expect(model.video == .test("second"))
    }

    @Test("Незнакомая ошибка не теряется, а объясняется как непредвиденная")
    func unknownErrorIsExplained() async throws {
        struct Surprise: Error {}
        try await failLookup(Surprise())
        guard case .unexpected(let details) = model.failure?.problem else {
            Issue.record("Ожидалась непредвиденная ошибка, а не \(String(describing: model.failure))")
            return
        }
        #expect(details.contains("Surprise"))
        #expect(model.failure?.canRetry == true)
    }

    @Test("Если служба сама прервала работу, окно не зависает")
    func serviceCancelsByItself() async throws {
        try await screen.show(.test())
        try await screen.startDownload()
        service.downloads[0].answer(.failure(CancellationError()))
        try await screen.wait { model.stage == .choosing(.test()) }

        model.paste("video:second")
        try await screen.wait { service.lookups.count == 2 }
        service.lookups[1].answer(.failure(CancellationError()))
        try await screen.wait { model.stage == .start }
    }

    // MARK: Enter

    @Test("Enter нажимает главную кнопку: скачать, показать в Finder, повторить")
    func enterPressesTheMainButton() async throws {
        let file = URL(filePath: "/Users/test/Downloads/Видео (1080p).mp4")
        try await screen.show(.test())
        model.confirm()
        try await screen.wait { service.downloads.count == 1 }
        service.downloads[0].answer(.failure(Problem.noInternet))
        try await screen.wait { model.failure != nil }
        model.confirm()
        try await screen.wait { service.downloads.count == 2 }
        service.downloads[1].answer(.success(file))
        try await screen.wait { model.finishedFile != nil }
        model.confirm()
        #expect(screen.filesShown == [file])
        #expect(service.lookups.count == 1)
    }

    @Test("Если ссылку в поле исправили, Enter сначала запрашивает новое видео")
    func enterAfterEditingLooksUpTheNewLink() async throws {
        try await screen.show(.test("first"))
        model.editLink("video:first2")
        model.confirm()
        #expect(model.stage == .lookingUp(VideoLink(videoID: "first2")))
    }
}
