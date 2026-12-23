@testable import FlownloadCore
import Foundation
import ImageIO
import TestSupport
import Testing

/// Настоящие yt-dlp и Deno, но без интернета.
@Suite(.needs("yt-dlp/yt-dlp_macos", "deno"), .timeLimit(.minutes(1)))
struct YtDlpOfflineTests {
    let folder = try! TemporaryFolder()

    @Test("7.3. Без интернета ошибка приходит не позже чем через 20 секунд")
    func failsFastWithoutInternet() async throws {
        var programs = try RealPrograms(in: folder, launcher: "sandbox-exec -p '(version 1)(allow default)(deny network*)'")
        programs.ytDlp.checkConnection = {}

        let start = ContinuousClock.now
        let failure = await #expect(throws: YtDlpFailure.self) {
            try await programs.ytDlp.answer(for: SampleVideo.shorts.link)
        }

        #expect(ContinuousClock.now - start < .seconds(20))
        #expect(failure?.exitCode == 1)
        #expect(failure?.message.hasPrefix("Unable to download API page: ") == true)
        #expect(failure?.message.contains("Failed to resolve") == true)
        #expect(try await stops(programs.running))
    }

    @Test("7.3. Если сеть есть, а ответа нет, приложение не ждёт несколько минут")
    func givesUpWhenTheNetworkIsSilent() async throws {
        // Все соединения yt-dlp идут на сервер, который принимает их и молчит.
        let silence = try await LocalServer { _ in nil }
        var programs = try RealPrograms(in: folder, launcher: "env https_proxy=\(silence.url.absoluteString)")
        programs.ytDlp.patience = .milliseconds(100)
        programs.ytDlp.checkConnection = {
            // Новую копию yt-dlp macOS при первом запуске проверяет около 8 секунд, и до сети он доходит не сразу.
            while !silence.requests.all.contains(where: { $0.hasPrefix("CONNECT www.youtube.com:443 ") }) {
                try await Task.sleep(for: .milliseconds(50))
            }
            try await YtDlp.reach(silence.url, within: 1)
        }

        let start = ContinuousClock.now
        let failure = await #expect(throws: YtDlpFailure.self) {
            try await programs.ytDlp.answer(for: SampleVideo.shorts.link)
        }

        #expect(ContinuousClock.now - start < .seconds(20))
        #expect(failure?.message.hasPrefix("Unable to download API page: www.youtube.com did not answer") == true)
        #expect(try await stops(programs.running))
    }

    @Test("7.3. В худшем случае на это уходит меньше 20 секунд")
    func patienceIsLimited() {
        let ytDlp = YtDlp(program: { folder.url }, deno: folder.url, cacheFolder: folder.url)

        // Если программа не слушается, ExternalProgram останавливает её силой через 2 секунды.
        #expect(ytDlp.patience + .seconds(YtDlp.connectionTimeout) + .seconds(2) < .seconds(20))
    }
}

/// Настоящий YouTube. Запуск: FLOWNLOAD_ONLINE=1 scripts/test.sh --filter YtDlpOnline
/// Всего 13 обращений к YouTube, перед каждым пауза.
@Suite(.online, .needs("yt-dlp/yt-dlp_macos", "deno"), .serialized, .timeLimit(.minutes(2)))
struct YtDlpOnlineTests {
    let folder = try! TemporaryFolder()

    @Test("2.1. Название, обложка и длительность как на странице YouTube", arguments: [
        SampleVideo.all[0], .shorts, .dubbed,
    ])
    func matchesThePage(video: SampleVideo) async throws {
        let programs = try RealPrograms(in: folder)
        try await pause()
        let answer = try await programs.ytDlp.answer(for: video.link)

        #expect(answer.videoID == video.id)
        #expect(answer.title == video.title)
        #expect(answer.seconds == video.seconds)

        // Название из независимого источника. В нём остаются лишние пробелы.
        let page = "https://www.youtube.com/oembed?format=json&url=\(video.link.url.absoluteString)"
        let oembed = try JSONSerialization.jsonObject(with: try await load(page)) as? [String: Any]
        let title = try #require(oembed?["title"] as? String)
        #expect(answer.title == title.split(separator: " ").joined(separator: " "))

        let cover = try await load(#require(answer.thumbnail?.absoluteString))
        let image = try #require(CGImageSourceCreateWithData(cover as CFData, nil))
        let size = try #require(CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any])
        #expect(size[kCGImagePropertyPixelWidth] as? Int == 1280)
        #expect(size[kCGImagePropertyPixelHeight] as? Int == 720)

        // Всё, что нужно следующим задачам: картинка для QuickTime и звук с пометкой оригинала.
        let formats = answer.formats.filter { $0.protocolName == "https" }
        #expect(formats.contains { $0.label == "1080p" && $0.videoCodec?.hasPrefix("avc1") == true && $0.bytes != nil })
        let sound = formats.filter { $0.videoCodec == nil && $0.audioCodec == "mp4a.40.2" }
        #expect(Set(sound.map(\.language)).count == video.tracks)
        #expect(sound.contains { $0.languagePreference == 10 } == (video.tracks > 1))

        // Следы остаются только в папке приложения.
        #expect(try programs.traces() == [])
        #expect(try await stops(programs.running))
    }

    @Test("7.2. Закрытое видео и возрастное ограничение вызывают ошибку", arguments: [
        ("Hml7pTdWnf8", "Private video"), ("HtVdAasjOgU", "confirm your age"),
    ])
    func explainsWhyThereIsNoVideo(id: String, reason: String) async throws {
        let programs = try RealPrograms(in: folder)
        try await pause()

        let failure = await #expect(throws: YtDlpFailure.self) {
            try await programs.ytDlp.answer(for: VideoLink(videoID: id))
        }

        #expect(failure?.exitCode == 1)
        #expect(failure?.message.contains(reason) == true)
    }

    @Test("4.3. Отмена настоящего запроса останавливает и yt-dlp, и Deno")
    func cancellationLeavesNothingBehind() async throws {
        let programs = try RealPrograms(in: folder)
        try await pause()
        let task = Task { try await programs.ytDlp.answer(for: SampleVideo.all[0].link) }
        // Deno работает около секунды в конце запроса.
        while try await !programs.running().contains(where: { $0.contains("/deno run") }) {
            try await Task.sleep(for: .milliseconds(20))
        }

        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(try await stops(programs.running))
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(try programs.traces() == [])
    }

    @Test("YouTube отвечает на проверку связи")
    func reachesYouTube() async throws {
        try await pause()
        try await YtDlp.reachYouTube()
    }

    private func pause() async throws {
        try await Task.sleep(for: .seconds(2.5))
    }

    private func load(_ address: String) async throws -> Data {
        try await pause()
        let (data, response) = try await GitHubReleases.network(URLRequest(url: #require(URL(string: address))))
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        return data
    }
}

/// Настоящие yt-dlp и Deno. Домашняя папка у них своя, поэтому видно, что они оставляют за собой.
struct RealPrograms: Sendable {
    var ytDlp: YtDlp
    private let folder: URL

    /// - Parameter launcher: команда, через которую запускается yt-dlp, например с запретом сети.
    init(in temporary: TemporaryFolder, launcher: String = "") throws {
        folder = temporary.url
        for name in ["home", "tmp"] {
            try FileManager.default.createDirectory(at: folder.appending(path: name), withIntermediateDirectories: true)
        }
        // По этой ссылке Deno можно отличить от чужих в списке процессов.
        let deno = folder.appending(path: "deno")
        try FileManager.default.createSymbolicLink(at: deno, withDestinationURL: ProjectPaths.helpers.appending(path: "deno"))
        let program = try temporary.makeProgram(named: "yt-dlp", script: """
            export HOME='\(folder.path)/home' TMPDIR='\(folder.path)/tmp'
            exec \(launcher) '\(ProjectPaths.helpers.path)/yt-dlp/yt-dlp_macos' "$@"
            """)
        ytDlp = YtDlp(program: { program }, deno: deno, cacheFolder: folder.appending(path: "cache"))
    }

    /// Команды тех процессов, которые запустил этот yt-dlp, и его самого.
    func running() async throws -> [String] {
        let list = try await ExternalProgram(url: URL(filePath: "/bin/ps")).run(["-axww", "-o", "command="]).output
        return list.split(separator: "\n").map(String.init).filter { $0.contains(folder.path) }
    }

    /// Что появилось в домашней и временной папках.
    func traces() throws -> [String] {
        try ["home", "tmp"].flatMap { try FileManager.default.subpathsOfDirectory(atPath: folder.appending(path: $0).path) }
    }
}
