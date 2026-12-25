@testable import FlownloadCore
import Foundation
import Testing

/// Загрузка, в которой что-то идёт не так.
@Suite(.needsDownloadPrograms, .timeLimit(.minutes(1)))
struct DownloadTroubleTests {
    // MARK: Связь

    @Test("Короткий обрыв связи и заминка сервера загрузке не мешают: она продолжается с того же места", arguments: [
        VideoServer.Reply.cut(after: 5000), .silence(after: 5000), .error("503 Service Unavailable"),
    ])
    func shortInterruption(trouble: VideoServer.Reply) async throws {
        let stand = try await DownloadStand([.fullHD, .aac], silence: 6) { _, attempt in attempt == 1 ? trouble : .data }

        let file = try await stand.download("1080p")

        #expect(try await PlayedFile(file).frames.count == 60)
        let starts = stand.server.requests.all.map(\.start)
        if case .error = trouble {
            #expect(starts == [0, 0, 0, 0])
        } else {
            #expect(starts[0] == 0 && 0 < starts[1] && starts[1] <= 5000)
            #expect(starts[2] == 0 && 0 < starts[3] && starts[3] <= 5000)
        }
        #expect(stand.questions.count == 1)
    }

    @Test("7.3. Если связь пропала надолго, приложение не ждёт вечно, говорит об этом и убирает за собой", arguments: [
        VideoServer.Reply.cut(after: 0), .silence(after: 0),
    ])
    func lostConnection(trouble: VideoServer.Reply) async throws {
        let stand = try await DownloadStand([.fullHD, .aac], silence: 2) { request, attempt in
            request.format == "137" && attempt == 1 ? .cut(after: 5000) : trouble
        }
        let request = try await stand.request("1080p")

        let start = ContinuousClock.now
        await #expect(throws: Problem.noInternet) { try await stand.downloader.download(request) { _ in } }

        #expect(ContinuousClock.now - start < .seconds(8))
        #expect(stand.saved == [])
        try await stand.expectNothingLeft()
    }

    // MARK: Ссылки

    @Test("Если ссылки перестали работать, приложение само берёт новые и продолжает с того же места")
    func newLinks() async throws {
        let stand = try await DownloadStand([.fullHD, .aac]) { request, attempt in
            if request.answer > 1 || request.format == "137" { return .data }
            return attempt == 1 ? .cut(after: 5000) : .error("403 Forbidden")
        }

        let file = try await stand.download("1080p")

        #expect(try await packets("a:0", of: file) == packets("a:0", of: ServedFormat.aac.url))
        #expect(stand.questions.count == 2)
        // Картинка уже скачана, поэтому второй раз её не просили.
        let again = stand.server.requests.all.filter { $0.answer == 2 }
        #expect(again.map(\.format) == ["140"])
        #expect(again.allSatisfy { 0 < $0.start && $0.start <= 5000 })
        #expect(stand.saved.count == 1)
        try await stand.expectNothingLeft()
    }

    @Test("В новом ответе номера форматов могут стать другими, а качество и озвучка остаются теми же")
    func newLinksWithOtherNumbers() async throws {
        let stand = try await DownloadStand(
            [.fullHD, .aac.dubbed(as: "140-0", "en", preference: -1), .aac.dubbed(as: "140-1", "ru", preference: 10)],
            next: [.fullHD, .aac.dubbed(as: "140-0", "ru", preference: 10), .aac.dubbed(as: "140-1", "en", preference: -1)]
        ) { request, _ in request.answer == 1 && request.format != "137" ? .error("403 Forbidden") : .data }

        _ = try await stand.download("1080p")

        #expect(stand.server.requests.all.filter { $0.answer == 2 }.map(\.format) == ["140-0"])
    }

    @Test("Если и новые ссылки не работают, это ошибка, а не бесконечные вопросы к YouTube")
    func linksNeverWork() async throws {
        let stand = try await DownloadStand([.fullHD, .aac]) { _, _ in .error("403 Forbidden") }

        let problem = await #expect(throws: Problem.self) { _ = try await stand.download("1080p") }

        #expect("\(String(describing: problem))".contains("HTTP Error 403"))
        #expect(stand.questions.count == 2)
        #expect(stand.saved == [])
        try await stand.expectNothingLeft()
    }

    @Test("4.1. Если выбранного качества больше нет, приложение не подменяет его другим")
    func qualityDisappeared() async throws {
        let stand = try await DownloadStand([.fullHD, .fourK, .aac], next: [.fullHD, .aac]) { request, _ in
            request.answer == 1 ? .error("403 Forbidden") : .data
        }

        let problem = await #expect(throws: Problem.self) { _ = try await stand.download("2160p") }

        #expect("\(String(describing: problem))".contains("2160p"))
        #expect(stand.server.requests.all.allSatisfy { $0.answer == 1 })
        #expect(stand.saved == [])
        try await stand.expectNothingLeft()
    }

    @Test("Скачивается видео из просьбы, даже если после него спросили о другом")
    func otherVideoInBetween() async throws {
        let stand = try await DownloadStand([.fullHD, .aac])
        let request = try await stand.request("1080p", .withoutSound)
        let other = VideoLink(videoID: "-kxepo4v5ng")
        _ = try await stand.downloader.details(for: other)

        _ = try await stand.downloader.download(request) { _ in }

        #expect(stand.questions == [stand.link, other, stand.link].map(\.url.absoluteString))
        #expect(stand.server.requests.all.map(\.answer) == [3])
    }

    // MARK: Компьютер

    @Test("7.4. Если папки нет, это видно сразу, до загрузки")
    func missingFolder() async throws {
        let stand = try await DownloadStand([.fullHD, .aac], folder: URL(filePath: "/Volumes/нет такой флешки/Видео"))

        await #expect(throws: Problem.folderUnavailable) { _ = try await stand.download("1080p") }

        #expect(stand.server.requests.all.isEmpty)
        try await stand.expectNothingLeft()
    }

    @Test("7.4. Если видео точно не поместится, это видно сразу, до загрузки")
    func notEnoughSpace() async throws {
        try await TestDisk.use(.macOS) { disk in
            // Диск на 40 МБ. Сначала скачиваются части, а потом из них собирается готовый файл, и это ещё столько же.
            let stand = try await DownloadStand([.fullHD.declaring(30_000_000), .aac], folder: disk.makeFolder())

            await #expect(throws: Problem.diskFull) { _ = try await stand.download("1080p") }

            #expect(stand.server.requests.all.isEmpty)
            #expect(stand.saved == [])
            try await stand.expectNothingLeft()
        }
    }

    @Test("На другой диск видео сохраняется так же, а временные файлы лежат на нём же", arguments: TestDisk.Format.allCases)
    func otherDisk(format: TestDisk.Format) async throws {
        try await TestDisk.use(format) { disk in
            let folder = try disk.makeFolder()
            let stand = try await DownloadStand([.fullHD, .aac], folder: folder, ffmpeg: """
                dirname "$out" > work
                exec "$FFMPEG" "$@"
                """)

            _ = try await stand.download("1080p")

            #expect(stand.saved == ["Видео - 100% - тест (1080p).mp4"])
            let work = try #require(stand.temporary.lines(of: "work").first)
            #expect(work.contains(folder.deletingLastPathComponent().path))
            try await stand.expectNothingLeft(work: work)
        }
    }

    @Test("Если ffmpeg не справился, это ошибка, и лишнего не остаётся")
    func brokenFFmpeg() async throws {
        let stand = try await DownloadStand([.fullHD, .aac], ffmpeg: "echo начало > \"$out\"; echo беда >&2; exit 1")

        let problem = await #expect(throws: Problem.self) { _ = try await stand.download("1080p") }

        #expect("\(String(describing: problem))".contains("беда"))
        #expect(stand.saved == [])
        try await stand.expectNothingLeft()
    }

    @Test("Если yt-dlp не узнал о видео, причина остаётся в ошибке")
    func unknownVideo() async throws {
        let stand = try await DownloadStand([.fullHD, .aac], question: "echo 'ERROR: [youtube] SkVqJ1SGeL0: беда' >&2; exit 1")

        await #expect(throws: Problem.unexpected(details: "беда")) { try await stand.downloader.details(for: stand.link) }
    }

    // MARK: Личное и сон

    @Test("Ответ YouTube с адресом человека в интернете не остаётся на диске, даже пока ffmpeg работает")
    func answerIsRemovedAtOnce() async throws {
        let stand = try await DownloadStand([.fullHD, .aac], ffmpeg: """
            ls -A "$(dirname "$out")" > files
            exec "$FFMPEG" "$@"
            """)

        _ = try await stand.download("1080p")

        // Здесь только картинка и звук.
        #expect(try stand.temporary.lines(of: "files").count == 2)
    }

    @Test("Пока идёт загрузка, Mac сам не засыпает")
    func keepsTheMacAwake() async throws {
        let stand = try await DownloadStand([.fullHD, .aac]) { _, _ in .silence(after: 5000) }
        let request = try await stand.request("1080p")

        let task = Task { try await stand.downloader.download(request) { _ in } }
        try await wait {
            // Список просьб не засыпать, которые macOS получила от программ.
            let list = try await ExternalProgram(url: URL(filePath: "/usr/bin/pmset")).run(["-g", "assertions"]).output
            return list.split(separator: "\n").contains {
                $0.contains("pid \(getpid())(") && $0.contains("PreventUserIdleSystemSleep") && $0.contains("Flownload")
            }
        }
        task.cancel()
        _ = await task.result
    }
}
