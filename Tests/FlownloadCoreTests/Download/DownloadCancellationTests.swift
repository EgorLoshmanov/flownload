@testable import FlownloadCore
import Foundation
import Testing

/// Признак 4.3: после отмены всё прекращается не позже чем через 5 секунд, и ничего лишнего не остаётся.
/// При закрытии приложения окно делает то же самое.
@Suite(.needsDownloadPrograms, .timeLimit(.minutes(1)))
struct DownloadCancellationTests {
    /// Когда отменяют загрузку. На каждом шаге программа зависает, чтобы отмена попала точно в него.
    enum Moment: String, CaseIterable, Sendable {
        case picture, sound, newLinks, joining, converting
    }

    @Test("4.3. Отменить можно на любом шаге", arguments: Moment.allCases)
    func cancellation(moment: Moment) async throws {
        // Подставной ffmpeg зависает и на просьбу закончить не отвечает.
        let hang = "trap '' TERM; echo начало > \"$out\"; touch reached; while true; do sleep 0.1; done"
        let ffmpeg = switch moment {
        case .joining: hang
        case .converting: "[[ \" $* \" == *hevc* ]] || exec \"$FFMPEG\" \"$@\"\n\(hang)"
        default: nil as String?
        }
        let stand = try await DownloadStand(
            [.fourK, .aac], question: "[ $number = 1 ] || { touch reached; sleep 60; }", ffmpeg: ffmpeg
        ) { request, _ in
            switch (moment, request.format) {
            case (.picture, "313"), (.sound, "140"): .silence(after: 5000)
            case (.newLinks, "140"): .error("403 Forbidden")
            default: .data
            }
        }
        let request = try await stand.request("2160p", convert: true)
        let reports = Collected<DownloadProgress>()
        let task = Task { try await stand.downloader.download(request) { reports.append($0) } }
        let reached = stand.temporary.url.appending(path: "reached").path
        try await wait {
            switch moment {
            case .picture: reports.all.contains { $0.fraction > 0 }
            case .sound: reports.all.contains { $0.fraction > 0.5 }
            default: FileManager.default.fileExists(atPath: reached)
            }
        }
        let work = try #require(stand.workFolders.unfinished.first)
        #expect(FileManager.default.fileExists(atPath: work))

        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(stand.saved == [])
        try await stand.expectNothingLeft(work: work)
    }

    @Test("4.3. Если отменили ещё до начала, ничего не запускается")
    func alreadyCancelled() async throws {
        let stand = try await DownloadStand([.fullHD, .aac])
        let request = try await stand.request("1080p")

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await stand.downloader.download(request) { _ in }
        }

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(stand.server.requests.all.isEmpty)
        #expect(stand.saved == [])
        try await stand.expectNothingLeft()
    }

    @Test("После отмены то же видео можно скачать снова")
    func downloadsAgain() async throws {
        let stand = try await DownloadStand([.fullHD, .aac]) { _, attempt in attempt == 1 ? .silence(after: 5000) : .data }
        let request = try await stand.request("1080p", .withoutSound)
        let task = Task { try await stand.downloader.download(request) { _ in } }
        try await wait { stand.server.requests.all.count == 1 }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }

        _ = try await stand.downloader.download(request) { _ in }

        #expect(stand.saved == ["Видео - 100% - тест (1080p).mp4"])
        // Недокачанное после отмены удалено, поэтому загрузка началась сначала. Спрашивать YouTube заново не пришлось.
        #expect(stand.server.requests.all.map(\.start) == [0, 0])
        #expect(stand.questions.count == 1)
    }
}
