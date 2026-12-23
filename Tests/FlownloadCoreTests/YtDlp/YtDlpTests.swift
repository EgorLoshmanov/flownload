@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Как приложение запускает yt-dlp. Вместо него здесь подставная программа.
@Suite(.timeLimit(.minutes(1)))
struct YtDlpTests {
    let folder = try! TemporaryFolder()
    let video = SampleVideo.shorts

    @Test("Запрашивает сведения с параметрами из docs/youtube-formats.md")
    func asksForDetails() async throws {
        let ytDlp = try folder.makeYtDlp(script: """
            printf '%s\\n' "$@" > '\(folder.url.path)/arguments'
            echo "$DENO_DIR" > '\(folder.url.path)/environment'
            cat '\(video.file.path)'
            """)

        let answer = try await ytDlp.answer(for: video.link)

        #expect(try answer == video.answer())
        #expect(try folder.lines(of: "arguments") == [
            "--ignore-config", "--no-playlist", "--no-cache-dir", "--no-plugin-dirs",
            "--js-runtimes", "deno:\(folder.url.path)/deno",
            "-J", "--extractor-args", "youtube:skip=hls,dash,translated_subs;player_client=default,-web_embedded",
            "--", "https://www.youtube.com/watch?v=-kxepo4v5ng",
        ])
        #expect(try folder.lines(of: "environment") == ["\(folder.url.path)/cache"])
    }

    @Test("К любому запуску добавляет общие параметры, а вывод отдаёт по ходу дела")
    func runsWithOwnArguments() async throws {
        let ytDlp = try folder.makeYtDlp(script: """
            printf '%s\\n' "$@"
            echo "$DENO_DIR" >&2
            exit 3
            """)
        let lines = Collected<ExternalProgram.Line>()

        let outcome = try await ytDlp.run(["--load-info-json", "два слова.json"]) { lines.append($0) }

        let arguments = [
            "--ignore-config", "--no-playlist", "--no-cache-dir", "--no-plugin-dirs",
            "--js-runtimes", "deno:\(folder.url.path)/deno", "--load-info-json", "два слова.json",
        ]
        #expect(outcome.exitCode == 3)
        #expect(outcome.output == arguments.joined(separator: "\n") + "\n")
        #expect(outcome.errors == "\(folder.url.path)/cache\n")
        #expect(lines.all.filter { $0 != .error("\(folder.url.path)/cache") } == arguments.map { .output($0) })
    }

    @Test("Перед каждым запуском узнаёт, где лежит yt-dlp: его могло заменить обновление")
    func asksWhereTheProgramIs() async throws {
        let programs = try ["старый", "новый"].map { try folder.makeProgram(named: $0, script: "echo \($0)") }
        let asked = Collected<Int>()
        let ytDlp = YtDlp(
            program: {
                asked.append(1)
                return programs[asked.all.count - 1]
            },
            deno: folder.url, cacheFolder: folder.url
        )

        #expect(asked.all.isEmpty)
        #expect(try await ytDlp.run([]) { _ in }.output == "старый\n")
        #expect(try await ytDlp.run([]) { _ in }.output == "новый\n")
    }

    @Test("Большой ответ доходит целиком")
    func readsHugeAnswers() async throws {
        let captions = String(repeating: #"{"ext": "vtt", "name": "Русский"}, "#, count: 400_000)
        let json = Data(#"{"id": "SkVqJ1SGeL0", "title": "Видео", "captions": [\#(captions)null]}"#.utf8)
        try json.write(to: folder.url.appending(path: "answer"))
        let ytDlp = try folder.makeYtDlp(script: "cat '\(folder.url.path)/answer'")

        let answer = try await ytDlp.answer(for: video.link)

        #expect(json.count > 12_000_000)
        #expect(answer.json == json)
        #expect(answer.title == "Видео")
    }

    @Test("Если yt-dlp не запустился или вернул не JSON, это ошибка, а не падение")
    func reportsABrokenProgram() async throws {
        let ytDlp = try folder.makeYtDlp(script: "echo 'Hello!'")
        let nonsense = await #expect(throws: YtDlpFailure.self) { try await ytDlp.answer(for: video.link) }
        #expect(nonsense?.exitCode == 0)

        try FileManager.default.removeItem(at: folder.url.appending(path: "yt-dlp"))
        let missing = await #expect(throws: YtDlpFailure.self) { try await ytDlp.answer(for: video.link) }
        #expect(missing == YtDlpFailure(exitCode: 127, message: "yt-dlp: No such file or directory"))
    }

    // MARK: Прямой эфир и премьера

    private static let noFormats = "No video formats found!; please report this issue on  https://example.com"

    @Test("Эфир и премьера узнаются, хотя скачивать в них пока нечего", arguments: [
        ("is_live", noFormats),
        ("is_upcoming", "This live event will begin in 4 days."),
        ("is_upcoming", "Premieres in 3 hours"),
    ])
    func recognisesABroadcast(status: String, error: String) async throws {
        let answer = try await nothingToDownload(status: status, error: error).answer(for: video.link)

        #expect(answer.isUnfinishedBroadcast)
        #expect(answer.liveStatus == status)
        #expect(answer.formats.isEmpty)
        #expect(try folder.lines(of: "log").count == 2)
    }

    @Test("Если форматов нет у обычного видео, ошибка остаётся ошибкой")
    func missingFormatsAreAFailure() async throws {
        let ytDlp = try nothingToDownload(status: "not_live", error: Self.noFormats)

        let failure = await #expect(throws: YtDlpFailure.self) { try await ytDlp.answer(for: video.link) }

        #expect(failure == YtDlpFailure(exitCode: 1, message: "No video formats found!"))
    }

    @Test("Любая другая ошибка приходит сразу, без второго запроса")
    func otherFailuresAreNotRepeated() async throws {
        let ytDlp = try folder.makeYtDlp(script: "echo раз >> '\(folder.url.path)/log'; echo 'ERROR: беда' >&2; exit 1")

        await #expect(throws: YtDlpFailure(exitCode: 1, message: "беда")) { try await ytDlp.answer(for: video.link) }

        #expect(try folder.lines(of: "log") == ["раз"])
    }

    /// Так yt-dlp отвечает, когда скачивать нечего: сначала ошибкой, а с особым параметром — сведениями без форматов.
    private func nothingToDownload(status: String, error: String) throws -> YtDlp {
        try folder.makeYtDlp(script: """
            echo запуск >> '\(folder.url.path)/log'
            if [[ " $* " == *" --ignore-no-formats-error "* ]]; then
                echo '{"id": "\(video.id)", "live_status": "\(status)", "formats": []}'
            else
                echo 'ERROR: [youtube] \(video.id): \(error)' >&2
                echo null
                exit 1
            fi
            """)
    }

    // MARK: Нет связи

    @Test("7.3. Если YouTube не отвечает, ошибка приходит сразу, а yt-dlp останавливается")
    func givesUpWithoutConnection() async throws {
        var ytDlp = try folder.makeYtDlp(script: "echo $$ > '\(folder.url.path)/numbers'; exec sleep 60")
        ytDlp.patience = .milliseconds(500)
        ytDlp.checkConnection = { throw URLError(.timedOut) }

        let start = ContinuousClock.now
        let failure = await #expect(throws: YtDlpFailure.self) { try await ytDlp.answer(for: video.link) }

        #expect(ContinuousClock.now - start < .seconds(5))
        // Начало такое же, как у самого yt-dlp без интернета.
        #expect(failure?.message.hasPrefix("Unable to download API page: ") == true)
        #expect(try await stops(folder.runningProcesses))
    }

    @Test("Медленный ответ не обрывается, пока YouTube отвечает")
    func waitsWhileConnected() async throws {
        let checks = Collected<Int>()
        var ytDlp = try folder.makeYtDlp(script: "sleep 1; cat '\(video.file.path)'")
        ytDlp.patience = .milliseconds(100)
        ytDlp.checkConnection = { checks.append(1) }

        #expect(try await ytDlp.answer(for: video.link).videoID == video.id)
        #expect(checks.all.count > 1)
    }

    // MARK: Отмена

    @Test("4.3. Отмена останавливает yt-dlp вместе с Deno, даже если в этот момент проверяется связь", arguments: [false, true])
    func cancellationStopsEverything(whileChecking: Bool) async throws {
        let checks = Collected<Int>()
        var ytDlp = try folder.makeYtDlp(script: "sleep 60 & echo $$ $! | tr ' ' '\\n' > '\(folder.url.path)/numbers'; wait")
        if whileChecking {
            ytDlp.patience = .zero
            ytDlp.checkConnection = {
                checks.append(1)
                // Как URLSession: при отмене бросает не CancellationError, а свою ошибку.
                do { try await Task.sleep(for: .seconds(60)) } catch { throw URLError(.cancelled) }
            }
        }
        let task = Task { [ytDlp] in try await ytDlp.answer(for: video.link) }
        while try folder.runningProcesses().count < 2 || (whileChecking && checks.all.isEmpty) {
            try await Task.sleep(for: .milliseconds(20))
        }

        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(try await stops(folder.runningProcesses))
        #expect(ContinuousClock.now - start < .seconds(5))
    }
}

/// Ждёт не дольше 5 секунд, пока процессы не исчезнут из списка. После сигнала на это уходят миллисекунды.
func stops<Process>(_ running: () async throws -> [Process]) async rethrows -> Bool {
    let start = ContinuousClock.now
    while try await !running().isEmpty {
        guard ContinuousClock.now - start < .seconds(5) else { return false }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return true
}

extension TemporaryFolder {
    /// Подставной yt-dlp. Его Deno и папка для временных файлов лежат здесь же, а связь с YouTube будто бы всегда есть.
    func makeYtDlp(script: String) throws -> YtDlp {
        let program = try makeProgram(named: "yt-dlp", script: script)
        var ytDlp = YtDlp(
            program: { program }, deno: url.appending(path: "deno"), cacheFolder: url.appending(path: "cache")
        )
        ytDlp.checkConnection = {}
        return ytDlp
    }

    func lines(of file: String) throws -> [String] {
        try String(contentsOf: url.appending(path: file), encoding: .utf8).split(separator: "\n").map(String.init)
    }

    /// Какие процессы ещё работают из тех, чьи номера сценарий записал в файл numbers.
    fileprivate func runningProcesses() throws -> [pid_t] {
        guard FileManager.default.fileExists(atPath: url.appending(path: "numbers").path) else { return [] }
        return try lines(of: "numbers").compactMap { pid_t($0) }.filter { kill($0, 0) == 0 }
    }
}
