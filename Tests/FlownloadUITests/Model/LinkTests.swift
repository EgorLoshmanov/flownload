import FlownloadCore
import FlownloadUI
import Testing

/// От ссылки до сведений о видео: признаки 1.2 и 2.5, отмена запроса и гонки.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LinkTests {
    let screen = TestScreen()
    var model: ScreenModel { screen.model }
    var service: ObedientVideoService { screen.service }

    // MARK: Как ссылка попадает в приложение

    @Test("Вставленная ссылка сразу запрашивает сведения, и видно, что приложение работает (2.5)")
    func pastedLinkIsLookedUpAtOnce() async throws {
        model.paste("video:first")

        #expect(model.stage == .lookingUp(VideoLink(videoID: "first")))
        #expect(model.linkText == "video:first")
        try await screen.wait { service.lookups.count == 1 }
        #expect(service.lookups[0].question == VideoLink(videoID: "first"))

        let video = VideoDetails.test("first")
        service.lookups[0].answer(.success(video))
        try await screen.wait { model.stage == .choosing(video) }
        #expect(model.video == video)
    }

    @Test("Набранная вручную ссылка ждёт, пока человек нажмёт Enter")
    func typedLinkWaitsForEnter() async throws {
        for end in 1..."video:first".count { model.editLink(String("video:first".prefix(end))) }
        try await screen.settle()
        #expect(model.stage == .start)
        #expect(service.lookups.isEmpty)

        model.confirm()

        #expect(model.stage == .lookingUp(VideoLink(videoID: "first")))
        try await screen.wait { service.lookups.count == 1 }
    }

    @Test("Ссылка, вставленная прямо в поле, тоже запрашивает сведения")
    func linkPastedIntoTheFieldIsLookedUp() {
        model.editLink("video:first")
        #expect(model.stage == .lookingUp(VideoLink(videoID: "first")))
    }

    @Test("Новая ссылка, вставленная рядом с прежней, заменяет её", arguments: ["video:first video:second", "video:second video:first"])
    func linkPastedNextToTheOldOneReplacesIt(text: String) async throws {
        try await screen.show(.test("first"))

        model.editLink(text)

        #expect(model.linkText == "video:second")
        #expect(model.stage == .lookingUp(VideoLink(videoID: "second")))
    }

    @Test("Ссылка, вставленная поверх прежней, запрашивает новое видео")
    func linkPastedOverTheOldOneIsLookedUp() async throws {
        try await screen.show(.test("first"))
        model.editLink("video:second")
        #expect(model.stage == .lookingUp(VideoLink(videoID: "second")))
    }

    @Test("Когда человек правит ссылку по одной букве, приложение ничего не запрашивает")
    func editingByHandDoesNotLookUp() async throws {
        try await screen.show(.test("first"))
        model.editLink("video:fXirst")
        model.editLink("video:fXirs")
        model.editLink("video:Xirs")
        #expect(model.stage == .choosing(.test("first")))
        #expect(service.lookups.count == 1)
    }

    @Test("Если ссылку скопировали вместе с другим текстом, в поле остаётся только ссылка")
    func onlyTheLinkStaysInTheField() {
        model.paste("  Смотри:\nvideo:first правда здорово?\n")
        #expect(model.linkText == "https://www.youtube.com/watch?v=first")
        #expect(model.stage == .lookingUp(VideoLink(videoID: "first")))
    }

    @Test("Пробелы и переводы строк вокруг ссылки не мешают")
    func spacesAroundTheLinkAreDropped() {
        model.paste("\n video:first \n")
        #expect(model.linkText == "video:first")
    }

    @Test("Пустая вставка и Enter в пустом поле ничего не делают", arguments: ["", "  \n "])
    func emptyTextChangesNothing(text: String) {
        model.paste(text)
        #expect(model.stage == .start)
        #expect(model.linkText == "")
        model.confirm()
        #expect(model.stage == .start)
    }

    // MARK: Неподходящие ссылки, признак 1.2

    @Test("Неподходящая ссылка вызывает понятное сообщение, и сразу можно вставить другую (1.2)", arguments: [
        ("просто текст", Problem.noLink), ("list:42", .playlist), ("site:example", .otherSite),
    ])
    func wrongLinkIsExplained(text: String, problem: Problem) async throws {
        model.paste(text)

        let failure = try #require(model.failure)
        #expect(failure.problem == problem)
        #expect(failure.message == TestScreen.message(for: problem))
        #expect(!failure.canRetry, "Повторять бессмысленно: ссылка останется той же")
        #expect(service.lookups.isEmpty)
        #expect(model.acceptsLink)

        try await screen.show(.test("second"))
        #expect(model.video == .test("second"))
    }

    @Test("Неподходящий текст, вставленный в пустое поле, тоже вызывает сообщение, а набранный — только после Enter")
    func wrongTextInTheField() {
        model.editLink("list:42")
        #expect(model.failure?.problem == .playlist)

        screen.relaunch()
        for text in ["н", "не", "нет"] { model.editLink(text) }
        #expect(model.stage == .start)
        model.confirm()
        #expect(model.failure?.problem == .noLink)
    }

    @Test("Ссылка на плейлист, вставленная рядом с прежней ссылкой, не запрашивает прежнее видео")
    func playlistNextToTheOldLinkIsExplained() async throws {
        try await screen.show(.test("first"))
        model.editLink("video:first list:42")
        #expect(model.failure?.problem == .playlist)
        #expect(service.lookups.count == 1)
    }

    // MARK: Гонки и отмена

    @Test("Ответ на старую ссылку не заменяет ответ на новую")
    func lateAnswerDoesNotReplaceTheNewOne() async throws {
        model.paste("video:first")
        try await screen.wait { service.lookups.count == 1 }
        model.paste("video:second")
        try await screen.wait { service.lookups.count == 2 }
        #expect(model.stage == .lookingUp(VideoLink(videoID: "second")))

        // Старый ответ пришёл раньше нового.
        service.lookups[0].answer(.success(.test("first")))
        try await screen.settle()
        #expect(model.stage == .lookingUp(VideoLink(videoID: "second")))

        service.lookups[1].answer(.success(.test("second")))
        try await screen.wait { model.stage == .choosing(.test("second")) }
    }

    @Test("Старый ответ и старая ошибка, опоздавшие после нового ответа, ничего не меняют", arguments: [
        Result<VideoDetails, any Error>.success(.test("first")), .failure(Problem.noInternet), .failure(CancellationError()),
    ])
    func answerAfterTheNewOneIsIgnored(late: Result<VideoDetails, any Error>) async throws {
        model.paste("video:first")
        try await screen.wait { service.lookups.count == 1 }
        try await screen.show(.test("second"))

        service.lookups[0].answer(late)
        try await screen.settle()

        #expect(model.stage == .choosing(.test("second")))
    }

    @Test("Новая ссылка прекращает прежний запрос")
    func newLinkCancelsTheOldLookup() async throws {
        model.paste("video:first")
        try await screen.wait { service.lookups.count == 1 }
        model.paste("video:second")
        try await screen.wait { service.lookups[0].isCancelled }
    }

    @Test("Запрос можно отменить: поздний ответ ничего не меняет, а Enter запрашивает снова")
    func lookupCanBeCancelled() async throws {
        model.paste("video:first")
        try await screen.wait { service.lookups.count == 1 }

        model.cancel()

        #expect(model.stage == .start)
        #expect(model.linkText == "video:first")
        try await screen.wait { service.lookups[0].isCancelled }
        service.lookups[0].answer(.success(.test("first")))
        try await screen.settle()
        #expect(model.stage == .start)

        model.confirm()
        try await screen.wait { service.lookups.count == 2 }
        #expect(model.stage == .lookingUp(VideoLink(videoID: "first")))
    }

    @Test("Отмена, когда отменять нечего, ничего не меняет")
    func cancelWithNothingToCancel() async throws {
        model.cancel()
        #expect(model.stage == .start)
        try await screen.show(.test())
        model.cancel()
        #expect(model.stage == .choosing(.test()))
    }
}

extension ScreenModel {
    var failure: Failure? {
        if case .failed(let failure) = stage { failure } else { nil }
    }
}
