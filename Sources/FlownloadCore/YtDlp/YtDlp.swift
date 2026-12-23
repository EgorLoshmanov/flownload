import Foundation

/// Запускает yt-dlp с параметрами, которые нужны приложению. Откуда они взялись, написано в docs/youtube-formats.md.
public struct YtDlp: Sendable {
    private let program: @Sendable () -> URL
    private let deno: URL
    private let cacheFolder: URL

    /// Обычно ответ приходит за 3–5 секунд. Если его нет дольше, приложение проверяет, отвечает ли YouTube вообще.
    var patience: Duration = .seconds(6)
    var checkConnection: @Sendable () async throws -> Void = YtDlp.reachYouTube
    /// Сколько ждать ответа на проверку связи, в секундах.
    static let connectionTimeout: TimeInterval = 10

    /// - Parameters:
    ///   - program: где сейчас лежит yt-dlp. Спрашивается перед каждым запуском: обновление может заменить программу.
    ///   - cacheFolder: папка приложения для временных файлов Deno. За её пределами следов не остаётся.
    public init(program: @escaping @Sendable () -> URL, deno: URL, cacheFolder: URL) {
        self.program = program
        self.deno = deno
        self.cacheFolder = cacheFolder
    }

    /// Узнаёт всё о видео. Бросает `YtDlpFailure` или `CancellationError`.
    ///
    /// Об эфире, который ещё не закончился, приходит ответ без форматов: смотрите `isUnfinishedBroadcast`.
    public func answer(for link: VideoLink) async throws -> YtDlpAnswer {
        let request = [
            "-J", "--extractor-args", "youtube:skip=hls,dash,translated_subs;player_client=default,-web_embedded",
        ]
        let address = ["--", link.url.absoluteString]

        let outcome = try await runWhileConnected(request + address)
        if outcome.succeeded { return try YtDlpAnswer(json: Data(outcome.output.utf8)) }

        let failure = YtDlpFailure(outcome)
        // Так yt-dlp отвечает, когда эфир идёт или премьера ещё не началась. Точно это видно по `live_status`,
        // но он приходит, только если попросить сведения без форматов. Сразу так просить нельзя:
        // остальные ошибки превратились бы в предупреждения.
        if failure.message.contains(#/No video formats found|live event|Premiere/#) {
            let outcome = try await runWhileConnected(request + ["--ignore-no-formats-error"] + address)
            if let answer = try? YtDlpAnswer(json: Data(outcome.output.utf8)), answer.isUnfinishedBroadcast {
                return answer
            }
        }
        throw failure
    }

    /// Запускает yt-dlp с общими параметрами и своими аргументами. Понадобится для скачивания.
    ///
    /// Если yt-dlp закончил с ошибкой, её текст даст `YtDlpFailure(outcome)`.
    /// Бросает `YtDlpFailure`, только если программа не запустилась, или `CancellationError`.
    public func run(
        _ arguments: [String],
        onLine: @escaping @Sendable (ExternalProgram.Line) -> Void
    ) async throws -> ExternalProgram.Outcome {
        let common = [
            "--ignore-config", "--no-playlist", "--no-cache-dir", "--no-plugin-dirs",
            "--js-runtimes", "deno:\(deno.path)",
        ]
        let ytDlp = ExternalProgram(url: program(), extraEnvironment: ["DENO_DIR": cacheFolder.path])
        do {
            return try await ytDlp.run(common + arguments, onLine: onLine)
        } catch let failure as ExternalProgram.LaunchFailure {
            throw YtDlpFailure(exitCode: 127, message: "\(ytDlp.url.lastPathComponent): \(failure.reason)")
        }
    }

    /// Запускает yt-dlp и останавливает его, если YouTube перестал отвечать: сам он повторял бы запросы несколько минут.
    private func runWhileConnected(_ arguments: [String]) async throws -> ExternalProgram.Outcome {
        try await withThrowingTaskGroup(of: ExternalProgram.Outcome.self) { group in
            group.addTask { try await run(arguments) { _ in } }
            group.addTask {
                while true {
                    try await Task.sleep(for: patience)
                    do {
                        try await checkConnection()
                    } catch {
                        try Task.checkCancellation()
                        let reason = (error as? URLError).map { "URLError \($0.code.rawValue)" } ?? "\(error)"
                        // Начало такое же, как у yt-dlp, когда нет интернета.
                        throw YtDlpFailure(
                            exitCode: 1, message: "Unable to download API page: www.youtube.com did not answer (\(reason))"
                        )
                    }
                }
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }
    }

    static func reachYouTube() async throws {
        try await reach(URL(string: "https://www.youtube.com/generate_204")!, within: connectionTimeout)
    }

    /// Проверяет, что по адресу кто-то отвечает. Что именно, не важно.
    static func reach(_ address: URL, within timeout: TimeInterval) async throws {
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "HEAD"
        request.httpShouldHandleCookies = false
        request.setValue("Flownload", forHTTPHeaderField: "User-Agent")
        _ = try await GitHubReleases.network(request)
    }
}
