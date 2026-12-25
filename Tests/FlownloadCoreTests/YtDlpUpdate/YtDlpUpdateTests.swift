@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признаки 8.1 и 8.4: свежая версия ставится сама и не мешает той, что сейчас работает.
/// Вместо GitHub свой сервер, вместо yt-dlp сценарий, вместо ключа его авторов пробный.
@Suite(.timeLimit(.minutes(1)))
struct YtDlpUpdateTests {
    let folder = try! TemporaryFolder()

    @Test("8.1. Устаревшая версия заменяется свежей, встроенная при этом не меняется")
    func installsTheNewVersion() async throws {
        try folder.bundle("2026.11.10")
        let server = try await ReleaseServer(FakeRelease("2026.12.12", in: folder))
        let library = folder.library(latest: "2026.12.12", from: server.url)

        #expect(await library.update() == .installed(version: "2026.12.12"))

        #expect(library.program() == folder.updates.appending(path: "2026.12.12/yt-dlp_macos"))
        #expect(try await version(of: library.program()) == "2026.12.12")
        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
        #expect(folder.names(in: folder.updates.appending(path: "2026.12.12")) == ["_internal", "yt-dlp_macos"])
        #expect(folder.names(in: folder.bundled) == ["_internal", "version.txt", "yt-dlp_macos"])
        #expect(try await version(of: folder.bundled.appending(path: "yt-dlp_macos")) == "2026.11.10")
    }

    @Test("Скачанная версия тоже устаревает. Прежняя остаётся на месте до следующего запуска приложения")
    func replacesADownloadedVersion() async throws {
        try folder.bundle("2026.10.01")
        try folder.install("2026.11.10")
        let server = try await ReleaseServer(FakeRelease("2026.12.12", in: folder))
        let library = folder.library(latest: "2026.12.12", from: server.url)

        #expect(await library.update() == .installed(version: "2026.12.12"))

        #expect(folder.names(in: folder.updates) == ["2026.11.10", "2026.12.12"])
        #expect(try await version(of: folder.updates.appending(path: "2026.11.10/yt-dlp_macos")) == "2026.11.10")
        library.removeLeftovers()
        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
    }

    @Test("Сначала скачиваются суммы и подпись и только потом архив. О человеке сервер не узнаёт ничего")
    func asksInOrderAndAnonymously() async throws {
        try folder.bundle("2026.11.10")
        let release = try await FakeRelease("2026.12.12", in: folder)
        let server = try await ReleaseServer(release)

        #expect(await folder.library(latest: "2026.12.12", from: server.url).update() == .installed(version: "2026.12.12"))

        #expect(server.files.all == release.files)
        // Каждый файл лежит по другому адресу, куда сервер отправляет сам, поэтому запросов вдвое больше.
        #expect(server.requests.all.count == 6)
        for request in server.requests.all {
            #expect(request.hasPrefix("GET /"))
            #expect(request.contains("\r\nUser-Agent: Flownload\r\n"))
            #expect(request.contains("\r\nAccept-Language: en\r\n"))
            #expect(!request.contains("\r\nCookie:"))
        }
    }

    @Test("Если новее ничего нет, ничего и не скачивается", arguments: [
        ("2026.12.12", nil), ("2027.01.15", nil), ("2026.11.10", "2026.12.12"), ("2026.11.10", "2027.01.15"),
    ])
    func staysUpToDate(bundled: String, downloaded: String?) async throws {
        try folder.bundle(bundled)
        if let downloaded { try folder.install(downloaded) }
        let server = try await ReleaseServer { _ in .error("404 Not Found") }

        #expect(await folder.library(latest: "2026.12.12", from: server.url).update() == .upToDate)

        #expect(server.requests.all.isEmpty)
        #expect(folder.names(in: folder.updates) == [downloaded].compactMap { $0 })
    }

    @Test("После обновления следующая проверка ничего не скачивает")
    func secondUpdateDoesNothing() async throws {
        try folder.bundle("2026.11.10")
        let server = try await ReleaseServer(FakeRelease("2026.12.12", in: folder))
        let library = folder.library(latest: "2026.12.12", from: server.url)

        #expect(await library.update() == .installed(version: "2026.12.12"))
        #expect(await library.update() == .upToDate)

        #expect(server.files.all.count == 3)
    }

    @Test("Приложение берёт yt-dlp только с официальной страницы и верит только ключу его авторов")
    func asksTheOfficialPage() async throws {
        let library = YtDlpLibrary(bundled: folder.bundled, updates: folder.updates)
        #expect(library.source.files.absoluteString == "https://github.com/yt-dlp/yt-dlp/releases/download")
        #expect(library.source.key == YtDlpSource().key)

        let requests = Collected<URLRequest>()
        let page = "https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12"
        try folder.bundle("2026.12.12")
        let asking = YtDlpLibrary(
            bundled: folder.bundled, updates: folder.updates,
            source: YtDlpSource(releases: .fake(address: page, requests: requests))
        )
        #expect(await asking.update() == .upToDate)
        #expect(requests.all.map(\.url?.absoluteString) == ["https://github.com/yt-dlp/yt-dlp/releases/latest"])
    }

    @Test("Новая версия появляется на своём месте целиком и уже проверенная пробным запуском")
    func appearsAtOnce() async throws {
        try folder.bundle("2026.11.10")
        let log = folder.url.appending(path: "log").path
        let place = folder.updates.appending(path: "2026.12.12").path
        let release = try await FakeRelease("2026.12.12", script: """
            [ -e '\(place)' ] && echo на месте >> '\(log)' || echo проба >> '\(log)'
            echo 2026.12.12
            """, in: folder)
        let server = try await ReleaseServer(release)
        let library = folder.library(latest: "2026.12.12", from: server.url)

        #expect(await library.update() == .installed(version: "2026.12.12"))
        #expect(try folder.lines(of: "log") == ["проба"])

        _ = try await version(of: library.program())
        #expect(try folder.lines(of: "log") == ["проба", "на месте"])
    }

    @Test("Испорченная версия с тем же номером заменяется исправной")
    func repairsABrokenCopy() async throws {
        try folder.bundle("2026.11.10")
        try folder.install("2026.12.12")
        try FileManager.default.removeItem(at: folder.updates.appending(path: "2026.12.12/yt-dlp_macos"))
        let server = try await ReleaseServer(FakeRelease("2026.12.12", in: folder))
        let library = folder.library(latest: "2026.12.12", from: server.url)

        #expect(await library.update() == .installed(version: "2026.12.12"))

        #expect(try await version(of: library.program()) == "2026.12.12")
        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
    }

    @Test("8.4. Обновление не прерывает работающую прежнюю версию, и её файлы остаются на месте")
    func doesNotDisturbTheRunningVersion() async throws {
        try folder.bundle("2026.10.01")
        let old = folder.updates.appending(path: "2026.11.10")
        let download = try await folder.startDownload(with: "2026.11.10", at: old)
        let server = try await ReleaseServer(FakeRelease("2026.12.12", in: folder))
        let library = folder.library(latest: "2026.12.12", from: server.url)
        #expect(library.program() == old.appending(path: "yt-dlp_macos"))

        #expect(await library.update() == .installed(version: "2026.12.12"))

        #expect(try await version(of: library.program()) == "2026.12.12")
        try folder.finishDownload()
        #expect(try await download.value == .init(exitCode: 0, output: "2026.11.10\n", errors: ""))
    }

    @Test("Медленная связь не мешает: важно, чтобы сервер не молчал, а не сколько длится загрузка")
    func waitsForASlowServer() async throws {
        try folder.bundle("2026.11.10")
        let release = try await FakeRelease("2026.12.12", in: folder)
        let server = try await ReleaseServer { file in
            file.hasSuffix(".zip") ? .slow(release.archive, parts: 16, pause: 0.25) : release.answer(file)
        }
        let library = folder.library(latest: "2026.12.12", from: server.url, silence: 2)

        let start = ContinuousClock.now
        #expect(await library.update() == .installed(version: "2026.12.12"))

        #expect(ContinuousClock.now - start > .seconds(3))
    }

    // MARK: Дважды подряд

    @Test("Два одновременных обновления скачивают архив один раз, и оба узнают, чем всё кончилось")
    func simultaneousUpdatesShareTheWork() async throws {
        try folder.bundle("2026.11.10")
        let release = try await FakeRelease("2026.12.12", in: folder)
        let server = try await ReleaseServer { file in
            file.hasSuffix(".zip") ? .slow(release.archive, parts: 5, pause: 0.1) : release.answer(file)
        }
        let library = folder.library(latest: "2026.12.12", from: server.url)

        let first = Task { await library.update() }
        while server.files.all.count < 3 { try await Task.sleep(for: .milliseconds(5)) }
        let second = Task { await library.update() }

        #expect(await [first.value, second.value] == [.installed(version: "2026.12.12"), .installed(version: "2026.12.12")])
        #expect(server.files.all == release.files)
        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
    }

    @Test("Две копии приложения обновляются одновременно и друг другу не мешают")
    func twoAppsDoNotCollide() async throws {
        try folder.bundle("2026.11.10")
        let server = try await ReleaseServer(FakeRelease("2026.12.12", in: folder))

        for _ in 1...10 {
            let results = await withTaskGroup(of: YtDlpUpdateResult.self) { group in
                for _ in 1...4 {
                    group.addTask { await folder.library(latest: "2026.12.12", from: server.url).update() }
                }
                return await group.reduce(into: []) { $0.append($1) }
            }

            #expect(results.allSatisfy { $0 == .installed(version: "2026.12.12") || $0 == .upToDate })
            #expect(folder.names(in: folder.updates) == ["2026.12.12"])
            #expect(try await version(of: folder.updates.appending(path: "2026.12.12/yt-dlp_macos")) == "2026.12.12")
            try FileManager.default.removeItem(at: folder.updates)
        }
    }
}
