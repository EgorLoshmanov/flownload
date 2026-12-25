@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Настоящие ответы YouTube. Запуск: FLOWNLOAD_ONLINE=1 scripts/test.sh --filter ProblemOnline
@Suite(.online, .needsDownloadPrograms, .serialized, .timeLimit(.minutes(1)))
struct ProblemOnlineTests {
    let temporary = try! TemporaryFolder()

    @Test("7.1, 7.2. Ссылки №17–21 из docs/test-videos.md", arguments: [
        ("Crd8hmWsxqQ", [Problem.unavailable]), ("Hml7pTdWnf8", [.privateVideo]), ("HtVdAasjOgU", [.ageRestricted]),
        // Платный фильм YouTube называет платным, только если продаёт его в этой стране.
        ("HzlZ2AYy7Fk", [.membersOnly]), ("yYr8q0y5Jfg", [.unavailable, .paid]),
    ])
    func explainsWhyThereIsNoVideo(id: String, problems: [Problem]) async throws {
        let programs = try RealPrograms(in: temporary)
        let downloader = VideoDownloader(ytDlp: programs.ytDlp, ffmpeg: FFmpeg(program: ProjectPaths.helpers.appending(path: "ffmpeg")))
        try await Task.sleep(for: .seconds(2.5))

        let problem = await #expect(throws: Problem.self) { try await downloader.details(for: VideoLink(videoID: id)) }

        #expect(try problems.contains(#require(problem)))
    }
}
