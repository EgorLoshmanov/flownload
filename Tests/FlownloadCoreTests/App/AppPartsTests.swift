@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Настоящие части приложения, соединённые друг с другом. Вместо программ сценарии, вместо GitHub свой сервер.
@Suite(.timeLimit(.minutes(1)))
struct AppPartsTests {
    let folder = try! TemporaryFolder()
    let link = VideoLink(videoID: "SkVqJ1SGeL0")
    var programs: HelperPrograms { HelperPrograms(folder: folder.url.appending(path: "Helpers")) }
    var defaults: UserDefaults { UserDefaults(suiteName: folder.url.appending(path: "settings").path)! }

    /// Вместо сведений о видео рассказывает о себе: в названии номер версии, а рядом то, с чем её запустили.
    /// Если рядом с тестом лежит файл `wait`, отвечает не сразу, а когда файл исчезнет.
    var script: String {
        """
        version=$(cat "$(dirname "$0")/_internal/version")
        [[ "$*" == *--version* ]] && echo "$version" && exit
        echo "$* DENO_DIR=$DENO_DIR" >> '\(folder.url.path)/questions'
        while [ -e '\(folder.url.path)/wait' ]; do sleep 0.02; done
        echo '{"id": "SkVqJ1SGeL0", "title": "yt-dlp '$version'", "duration": 2, "formats": [{"format_id": "140",
            "ext": "m4a", "protocol": "https", "vcodec": "none", "acodec": "mp4a.40.2", "url": "http://127.0.0.1:1/140"}]}'
        """
    }

    func bundle(_ version: String) throws {
        let place = programs.folder.appending(path: "yt-dlp")
        try folder.makeCopy(of: version, at: place, script: script)
        try Data("\(version)\n".utf8).write(to: place.appending(path: "version.txt"))
    }

    @Test("8.1, 8.4. Старый yt-dlp заменяется сам: начатое он доделывает, а о следующем видео спрашивают уже свежий")
    func usesTheFreshVersion() async throws {
        try bundle("2026.11.10")
        let wait = folder.url.appending(path: "wait")
        try Data().write(to: wait)
        let server = try await ReleaseServer(FakeRelease("2026.12.12", script: script, in: folder))
        let parts = AppParts(
            programs: programs, caches: folder.url.appending(path: "caches"), defaults: defaults,
            library: YtDlpLibrary(
                bundled: programs.folder.appending(path: "yt-dlp"), updates: folder.updates,
                source: YtDlpSource(
                    releases: .fake(address: "https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12"),
                    files: server.url, key: TestKey.trusted.publicKey
                )
            )
        )
        let first = Task { try await parts.video.details(for: link) }
        try await FlownloadCoreTests.wait { folder.has("questions") }

        let upkeep = Task { await parts.keepInOrder() }
        try await FlownloadCoreTests.wait { folder.names(in: folder.updates) == ["2026.12.12"] }
        try FileManager.default.removeItem(at: wait)

        #expect(try await first.value.title == "yt-dlp 2026.11.10")
        #expect(try await parts.video.details(for: link).title == "yt-dlp 2026.12.12")
        upkeep.cancel()
        await upkeep.value
    }

    @Test("Программы берутся из приложения, а временные файлы Deno остаются в папке приложения")
    func usesBundledPrograms() async throws {
        try bundle("2026.11.10")
        let parts = AppParts(
            programs: programs, support: folder.url.appending(path: "support"), caches: folder.url.appending(path: "caches"),
            defaults: defaults
        )

        #expect(try await parts.video.details(for: link).title == "yt-dlp 2026.11.10")

        let question = try #require(folder.lines(of: "questions").first)
        #expect(question.contains("--js-runtimes deno:\(programs.deno.path) "))
        #expect(question.hasSuffix(" DENO_DIR=\(folder.url.path)/caches/deno"))
    }

    @Test("4.3. Что осталось от прошлого запуска, убирается при следующем: и недокачанное видео, и прежний yt-dlp")
    func cleansUpAfterACrash() async throws {
        try bundle("2026.12.12")
        let support = folder.url.appending(path: "support")
        let old = support.appending(path: "yt-dlp/2026.11.10")
        try folder.makeCopy(of: "2026.11.10", at: old)
        let abandoned = try WorkFolders(defaults: defaults).create(near: folder.url)
        let parts = AppParts(
            programs: programs, support: support, caches: folder.url.appending(path: "caches"), defaults: defaults
        )

        parts.removeLeftovers()

        #expect(!FileManager.default.fileExists(atPath: abandoned.path))
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(WorkFolders(defaults: defaults).unfinished == [])
    }
}
