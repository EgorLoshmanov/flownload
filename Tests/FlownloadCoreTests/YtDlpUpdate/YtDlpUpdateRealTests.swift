@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Настоящий yt-dlp и настоящая подпись его авторов.
struct YtDlpUpdateRealTests {
    /// Архив, который скачал Helpers/prebuilt/fetch.sh.
    private static let archive = ProjectPaths.root.appending(path: "downloads/archives/yt-dlp-2026.12.12.zip")

    let folder = try! TemporaryFolder()

    @Test(
        "Официальный выпуск проходит все проверки и запускается. Интернет не нужен: файлы уже скачаны",
        .enabled(if: FileManager.default.fileExists(atPath: archive.path), "Нет архива: bash Helpers/prebuilt/fetch.sh"),
        .timeLimit(.minutes(5))
    )
    func installsTheOfficialRelease() async throws {
        try folder.bundle("2026.11.10")
        let sample = ProjectPaths.root.appending(path: "samples/yt-dlp-release")
        let server = try await ReleaseServer { file in
            let place = file.hasSuffix(".zip") ? Self.archive : sample.appending(path: file)
            return (try? Data(contentsOf: place)).map { .file($0) } ?? .error("404 Not Found")
        }
        // Ключ не подменён: подпись сверяется с настоящим.
        let library = YtDlpLibrary(
            bundled: folder.bundled, updates: folder.updates,
            source: YtDlpSource(
                releases: .fake(address: "https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12"), files: server.url
            )
        )

        #expect(await library.update() == .installed(version: "2026.12.12"))

        #expect(library.program() == folder.updates.appending(path: "2026.12.12/yt-dlp_macos"))
        #expect(try await version(of: library.program()) == "2026.12.12")
        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
    }

    @Test("8.1. Свежая версия сама скачивается с GitHub и запускается: 55 МБ", .online, .timeLimit(.minutes(15)))
    func installsFromGitHub() async throws {
        try folder.bundle("2026.01.01")
        let library = YtDlpLibrary(bundled: folder.bundled, updates: folder.updates)

        let latest = try await GitHubReleases().latest(of: "yt-dlp/yt-dlp").version
        #expect(await library.update() == .installed(version: latest))

        #expect(library.program() == folder.updates.appending(path: "\(latest)/yt-dlp_macos"))
        #expect(try await version(of: library.program()) == latest)
        #expect(folder.names(in: folder.updates) == [latest])
        #expect(await library.update() == .upToDate)
    }
}
