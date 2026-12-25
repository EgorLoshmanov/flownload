@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Ф7 на настоящих yt-dlp и ffmpeg: что бы ни случилось, приложение узнаёт причину и не зависает.
@Suite(.needsDownloadPrograms, .timeLimit(.minutes(1)))
struct TroubleTests {
    // MARK: Сведения о видео

    @Test("7.2. Причина видна по ответу YouTube, даже если это не ошибка", arguments: [
        (#"s|}$|, "live_status": "is_live"}|"#, Problem.live), (#"s|}$|, "live_status": "is_upcoming"}|"#, .live),
        (#"s|}$|, "age_limit": 18}|"#, .ageRestricted),
        // Вместо платного фильма yt-dlp отдаёт его трейлер.
        (#"s|"VIDEO"|"trailer0000"|"#, .paid),
    ])
    func answerTellsWhy(change: String, problem: Problem) async throws {
        let stand = try await DownloadStand([.fullHD, .aac], question: "sed -i '' '\(change)' answer-1.json")

        await #expect(throws: problem) { try await stand.downloader.details(for: stand.link) }
    }

    @Test("Если в ответе нечего скачивать, это ошибка, а не пустая карточка")
    func nothingToDownload() async throws {
        let stand = try await DownloadStand([])

        let problem = await #expect(throws: Problem.self) { try await stand.downloader.details(for: stand.link) }

        #expect("\(String(describing: problem))".contains("unexpected"))
    }

    @Test("7.3. Интернет отключён только для приложения: об этом сказано не позже чем через 20 секунд")
    func offline() async throws {
        let temporary = try TemporaryFolder()
        let programs = try RealPrograms(in: temporary, launcher: Self.withoutNetwork)
        let downloader = VideoDownloader(ytDlp: programs.ytDlp, ffmpeg: FFmpeg(program: ProjectPaths.helpers.appending(path: "ffmpeg")))

        let start = ContinuousClock.now
        await #expect(throws: Problem.noInternet) { try await downloader.details(for: SampleVideo.shorts.link) }

        #expect(ContinuousClock.now - start < .seconds(20))
        #expect(try await stops(programs.running))
    }

    // MARK: Загрузка

    @Test("7.3, 7.5. Во время загрузки понадобились новые ссылки, а YouTube их не даёт", arguments: [
        ("echo 'ERROR: [youtube] SkVqJ1SGeL0: Sign in to confirm you’re not a bot.' >&2; exit 1", Problem.botCheck),
        ("exec \(Self.withoutNetwork) \"$@\"", .noInternet),
    ])
    func noNewLinks(answer: String, problem: Problem) async throws {
        let stand = try await DownloadStand([.fullHD, .aac], question: "[ $number = 1 ] || { \(answer); }") { _, _ in
            .error("403 Forbidden")
        }

        await #expect(throws: problem) { _ = try await stand.download("1080p") }

        #expect(stand.saved == [])
        try await stand.expectNothingLeft()
    }

    @Test("7.4. Место на диске кончилось посреди загрузки: YouTube не назвал размер, и заранее это не узнать")
    func diskFullWhileDownloading() async throws {
        try await TestDisk.use(.macOS) { disk in
            let huge = ServedFormat.fullHD.padded(by: 45_000_000).declaring(nil)
            let stand = try await DownloadStand([huge, .aac], folder: disk.makeFolder())

            await #expect(throws: Problem.diskFull) { _ = try await stand.download("1080p") }

            #expect(stand.saved == [])
            try await stand.expectNothingLeft()
        }
    }

    @Test("7.4. Место на диске кончилось, когда соединяются картинка и звук")
    func diskFullWhileJoining() async throws {
        try await TestDisk.use(.macOS) { disk in
            let stand = try await DownloadStand([.fullHD, .aac], folder: disk.makeFolder(), ffmpeg: """
                dd if=/dev/zero of="$(dirname "$out")/чужой файл" bs=4k 2> /dev/null
                exec "$FFMPEG" "$@"
                """)

            await #expect(throws: Problem.diskFull) { _ = try await stand.download("1080p") }

            #expect(stand.saved == [])
            try await stand.expectNothingLeft()
        }
    }

    @Test("7.4. Флешку вынули посреди загрузки")
    func diskRemovedWhileDownloading() async throws {
        try await TestDisk.use(.exFAT) { disk in
            let folder = try disk.makeFolder()
            // Файлы приходят маленькими частями, поэтому времени вынуть флешку достаточно.
            let stand = try await DownloadStand([.fullHD, .aac], folder: folder) { _, _ in .cut(after: 2500) }
            let request = try await stand.request("1080p")
            let reports = Collected<DownloadProgress>()
            let task = Task { try await stand.downloader.download(request) { reports.append($0) } }
            try await wait { reports.all.contains { $0.fraction > 0 } }

            _ = try await ExternalProgram(url: URL(filePath: "/usr/bin/hdiutil"))
                .run(["detach", "-quiet", "-force", folder.deletingLastPathComponent().path])

            await #expect(throws: Problem.folderUnavailable) { try await task.value }
            #expect(try await stops(stand.programs.running))
        }
    }

    @Test("7.4. Флешку вынули, когда соединяются картинка и звук")
    func diskRemovedWhileJoining() async throws {
        try await TestDisk.use(.exFAT) { disk in
            let folder = try disk.makeFolder()
            let stand = try await DownloadStand([.fullHD, .aac], folder: folder, ffmpeg: """
                hdiutil detach -quiet -force '\(folder.deletingLastPathComponent().path)'
                exec "$FFMPEG" "$@"
                """)

            await #expect(throws: Problem.folderUnavailable) { _ = try await stand.download("1080p") }
        }
    }

    /// Запускает программу без доступа к сети. Остальной компьютер остаётся в сети.
    private static let withoutNetwork = "sandbox-exec -p '(version 1)(allow default)(deny network*)'"
}
