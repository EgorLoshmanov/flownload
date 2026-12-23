import FlownloadCore
import FlownloadUI
import Foundation
import Testing

/// Служба, которая отвечает только тогда, когда велит тест. Отмену она замечает, но, как и настоящая, отвечает не сразу.
@MainActor
final class ObedientVideoService: VideoService {
    @MainActor
    final class Call<Question: Sendable, Answer: Sendable> {
        let question: Question
        private(set) var isCancelled = false
        private var reply: CheckedContinuation<Answer, any Error>?

        init(_ question: Question) { self.question = question }

        func answer(_ result: Result<Answer, any Error>) {
            reply?.resume(with: result)
            reply = nil
        }

        fileprivate func waitForAnswer() async throws -> Answer {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { reply = $0 }
            } onCancel: {
                Task { @MainActor in self.isCancelled = true }
            }
        }
    }

    private(set) var lookups: [Call<VideoLink, VideoDetails>] = []
    private(set) var downloads: [Call<DownloadRequest, URL>] = []
    private var reports: [@Sendable (DownloadProgress) -> Void] = []

    func details(for link: VideoLink) async throws -> VideoDetails {
        let call = Call<VideoLink, VideoDetails>(link)
        lookups.append(call)
        return try await call.waitForAnswer()
    }

    func download(_ request: DownloadRequest, onProgress: @escaping @Sendable (DownloadProgress) -> Void) async throws -> URL {
        let call = Call<DownloadRequest, URL>(request)
        downloads.append(call)
        reports.append(onProgress)
        return try await call.waitForAnswer()
    }

    /// Сообщает о ходе загрузки. По умолчанию — последней начатой.
    func report(_ fraction: Double, stage: DownloadProgress.Stage = .downloading, secondsLeft: Int? = nil, download: Int? = nil) {
        reports[download ?? reports.count - 1](DownloadProgress(stage: stage, fraction: fraction, secondsLeft: secondsLeft))
    }
}

/// Модель экрана вместе с подставными службами и записью всего, о чём она их просила.
@MainActor
final class TestScreen {
    let service = ObedientVideoService()
    private(set) var model: ScreenModel!

    var folder = URL(filePath: "/Users/test/Downloads")
    /// Что ответит человек на вопрос о папке. Пусто — передумал.
    var nextFolder: URL?
    var release: AppRelease?
    var reminderShown = true
    private(set) var releaseChecks = 0
    private(set) var filesShown: [URL] = []
    private(set) var pagesOpened: [URL] = []

    init() { relaunch() }

    /// Запускает приложение заново: модель новая, а всё, что было сохранено, остаётся.
    func relaunch() {
        model = ScreenModel(services: ScreenServices(
            video: service,
            readLink: { try TestScreen.readLink($0) },
            message: { TestScreen.message(for: $0) },
            folder: { self.folder },
            askForFolder: { _ in self.nextFolder },
            rememberFolder: { self.folder = $0 },
            showInFinder: { self.filesShown.append($0) },
            newRelease: { self.releaseChecks += 1; return self.release },
            openPage: { self.pagesOpened.append($0) },
            wasRightsReminderShown: { self.reminderShown },
            rememberRightsReminder: { self.reminderShown = true }
        ))
    }

    /// Простое чтение ссылок: «video:код» — видео, «list:» — плейлист, «site:» — другой сайт.
    static func readLink(_ text: String) throws -> VideoLink {
        if text.contains("list:") { throw Problem.playlist }
        if text.contains("site:") { throw Problem.otherSite }
        guard let code = text.firstMatch(of: /video:(\w+)/)?.1 else { throw Problem.noLink }
        return VideoLink(videoID: String(code))
    }

    static func message(for problem: Problem) -> ProblemMessage {
        ProblemMessage(title: Phrase(ru: "Ошибка", en: "Error"), advice: Phrase(ru: "\(problem)", en: "\(problem)"))
    }

    // MARK: Дойти до нужного состояния

    /// Вставляет ссылку и отвечает на запрос сведений. После этого на экране карточка видео.
    func show(_ video: VideoDetails) async throws {
        let count = service.lookups.count
        model.paste("video:\(video.link.videoID)")
        try await wait { self.service.lookups.count == count + 1 }
        service.lookups[count].answer(.success(video))
        try await wait { self.model.stage == .choosing(video) }
    }

    /// Нажимает «Скачать» и ждёт, пока служба получит запрос.
    func startDownload() async throws {
        let count = service.downloads.count
        model.download()
        try await wait { self.service.downloads.count == count + 1 }
    }

    /// Ждёт, пока условие выполнится, но не дольше пяти секунд.
    func wait(until condition: @MainActor () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                Issue.record("Не дождались за 5 секунд. Сейчас на экране: \(model.stage)", sourceLocation: sourceLocation)
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    /// Даёт всем начатым делам закончиться, чтобы проверить, что они ничего не изменили.
    func settle() async throws {
        for _ in 0..<20 { await Task.yield() }
        try await Task.sleep(for: .milliseconds(30))
    }
}

// MARK: Видео для тестов

extension QualityOption {
    static func test(_ label: String, lines: Int, bytes: Int64? = 30_000_000, quickTime: Bool = true) -> QualityOption {
        QualityOption(label: label, lines: lines, videoFormatID: "f\(label)", videoBytes: bytes, opensInQuickTime: quickTime)
    }
}

extension VideoDetails {
    /// Видео до 4K. Заранее выбрано 1080p, выше 1080p QuickTime не открывает.
    static func test(
        _ code: String = "first", title: String = "Видео",
        qualities: [QualityOption] = [
            .test("360p", lines: 360, bytes: 10_000_000),
            .test("1080p", lines: 1080, bytes: 40_000_000),
            .test("2160p", lines: 2160, bytes: 300_000_000, quickTime: false),
        ],
        preselected: QualityOption.ID? = "1080p", audio: String? = "140", audioBytes: Int64? = 2_000_000
    ) -> VideoDetails {
        VideoDetails(
            link: VideoLink(videoID: code), title: title, seconds: 150, thumbnail: nil,
            qualities: qualities, preselected: preselected, audioFormatID: audio, audioBytes: audioBytes
        )
    }
}
