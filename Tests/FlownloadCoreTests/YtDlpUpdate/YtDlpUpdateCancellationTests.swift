@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Приложение закрывают посреди обновления: всё останавливается быстрее 5 секунд, программ и файлов не остаётся.
@Suite(.timeLimit(.minutes(1)))
struct YtDlpUpdateCancellationTests {
    let folder = try! TemporaryFolder()

    enum Step: CaseIterable {
        case askingForTheVersion, loadingSums, loadingTheArchive, trial, stubbornTrial
    }

    @Test("Отмена действует на любом шаге", arguments: Step.allCases)
    func stopsAtAnyStep(step: Step) async throws {
        try folder.bundle("2026.11.10")
        // Программа записывает свой номер и номер помощника и ничего не отвечает.
        let hangs = "sleep 60 & echo $$ $! | tr ' ' '\\n' > '\(folder.url.path)/numbers'; wait"
        let stubborn = "trap '' TERM; \(hangs); while true; do sleep 1; done"
        let release = try await FakeRelease(
            "2026.12.12", script: step == .stubbornTrial ? stubborn : hangs, extra: .random(300_000), in: folder
        )
        let server = try await ReleaseServer { file in
            switch step {
            case .loadingSums where file.hasSuffix("SUMS"): .silence(release.sums)
            case .loadingTheArchive where file.hasSuffix(".zip"): .silence(release.archive)
            default: release.answer(file)
            }
        }
        let questions = Collected<URLRequest>()
        let silent = GitHubReleases { request in
            questions.append(request)
            try await Task.sleep(for: .seconds(60))
            throw URLError(.timedOut)
        }
        let library = step == .askingForTheVersion
            ? YtDlpLibrary(bundled: folder.bundled, updates: folder.updates, source: YtDlpSource(releases: silent))
            : folder.library(latest: "2026.12.12", from: server.url)

        let task = Task { await library.update() }
        try await wait {
            switch step {
            case .askingForTheVersion: !questions.all.isEmpty
            case .loadingSums: server.files.all.count == 1
            // Ждём, пока начало архива окажется на диске.
            case .loadingTheArchive: try folder.bytes(in: folder.updates) > 100_000
            case .trial, .stubbornTrial: try folder.running().count == 2
            }
        }

        let start = ContinuousClock.now
        task.cancel()
        let result = await task.value
        #expect(ContinuousClock.now - start < .seconds(5))

        #expect(result == .failed(reason: "cancelled"))
        #expect(folder.names(in: folder.updates) == [])
        #expect(try folder.running() == [])
        #expect(library.program() == folder.bundled.appending(path: "yt-dlp_macos"))
        if step == .loadingSums || step == .loadingTheArchive {
            // Связь с сервером тоже закрыта.
            try await wait { server.abandoned.all.count == 1 }
        }
    }

    @Test("Когда бы ни пришла отмена, новая версия либо стоит целиком, либо её нет совсем")
    func neverLeavesHalfOfAVersion() async throws {
        try folder.bundle("2026.11.10")
        let script = "echo $$ >> '\(folder.url.path)/numbers'; cat \"$(dirname \"$0\")/_internal/version\""
        let server = try await ReleaseServer(FakeRelease("2026.12.12", script: script, extra: .random(300_000), in: folder))

        for delay in stride(from: 0, to: 200, by: 5) {
            let library = folder.library(latest: "2026.12.12", from: server.url)
            let task = Task { await library.update() }
            try await Task.sleep(for: .milliseconds(delay))
            task.cancel()
            let result = await task.value

            #expect(try folder.running() == [])
            if result == .installed(version: "2026.12.12") {
                #expect(folder.names(in: folder.updates) == ["2026.12.12"])
                #expect(try await version(of: library.program()) == "2026.12.12")
                try FileManager.default.removeItem(at: folder.updates)
            } else {
                #expect(result == .failed(reason: "cancelled"))
                #expect(folder.names(in: folder.updates) == [])
            }
        }
    }

    @Test("Если отменить ещё до начала, запросов нет")
    func doesNotStartWhenAlreadyCancelled() async throws {
        try folder.bundle("2026.11.10")
        let requests = Collected<URLRequest>()
        let releases = GitHubReleases.fake(address: "https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12", requests: requests)
        let library = YtDlpLibrary(bundled: folder.bundled, updates: folder.updates, source: YtDlpSource(releases: releases))

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await library.update()
        }

        #expect(await task.value == .failed(reason: "cancelled"))
        #expect(requests.all.isEmpty)
    }

    // MARK: Два обновления одновременно

    @Test("Отмена одного из двух одновременных обновлений другому не мешает, а отменённое не ждёт конца", arguments: [0, 1])
    func oneCancellationKeepsTheOther(cancelled: Int) async throws {
        try folder.bundle("2026.11.10")
        let release = try await FakeRelease("2026.12.12", in: folder)
        let server = try await ReleaseServer { file in
            file.hasSuffix(".zip") ? .slow(release.archive, parts: 4, pause: 0.5) : release.answer(file)
        }
        let library = folder.library(latest: "2026.12.12", from: server.url)
        let updates = try await startTwo(library, server)

        updates[cancelled].cancel()

        #expect(await updates[cancelled].value == .failed(reason: "cancelled"))
        #expect(library.program() == folder.bundled.appending(path: "yt-dlp_macos"))
        #expect(await updates[1 - cancelled].value == .installed(version: "2026.12.12"))
        #expect(server.files.all == release.files)
        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
    }

    @Test("Когда отменены оба, останавливается всё, а следующее обновление проходит как обычно")
    func cancellingBothStopsEverything() async throws {
        try folder.bundle("2026.11.10")
        let release = try await FakeRelease("2026.12.12", in: folder)
        let attempts = Collected<String>()
        let server = try await ReleaseServer { file in
            guard file.hasSuffix(".zip") else { return release.answer(file) }
            attempts.append(file)
            return attempts.all.count == 1 ? .silence(release.archive) : .file(release.archive)
        }
        let library = folder.library(latest: "2026.12.12", from: server.url)
        let updates = try await startTwo(library, server)

        let start = ContinuousClock.now
        updates.forEach { $0.cancel() }
        for update in updates { #expect(await update.value == .failed(reason: "cancelled")) }
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(folder.names(in: folder.updates) == [])
        try await wait { server.abandoned.all.count == 1 }

        #expect(await library.update() == .installed(version: "2026.12.12"))
    }

    /// Запускает два обновления сразу и ждёт, пока начнёт скачиваться архив.
    private func startTwo(_ library: YtDlpLibrary, _ server: ReleaseServer) async throws -> [Task<YtDlpUpdateResult, Never>] {
        let first = Task { await library.update() }
        try await wait { await library.updating.waiting == 1 }
        let second = Task { await library.update() }
        try await wait { await library.updating.waiting == 2 && server.files.all.count == 3 }
        return [first, second]
    }

    private func wait(until isReady: () async throws -> Bool) async throws {
        while try await !isReady() { try await Task.sleep(for: .milliseconds(5)) }
    }
}

extension TemporaryFolder {
    /// Сколько байт занимают все файлы в папке.
    fileprivate func bytes(in folder: URL) throws -> Int {
        let files = FileManager.default.enumerator(atPath: folder.path)
        var sum = 0
        while files?.nextObject() != nil { sum += files?.fileAttributes?[.size] as? Int ?? 0 }
        return sum
    }
}
