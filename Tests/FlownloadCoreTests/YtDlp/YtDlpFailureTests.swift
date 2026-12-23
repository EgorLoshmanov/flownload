import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признаки 7.1–7.3: по ошибке yt-dlp можно понять, что случилось. Тексты взяты из samples/youtube/errors.
@Suite(.timeLimit(.minutes(1)))
struct YtDlpFailureTests {
    let folder = try! TemporaryFolder()

    @Test("От ошибки остаётся только суть: без предупреждений, служебных пометок и советов для командной строки", arguments: [
        ("Crd8hmWsxqQ", "This video is unavailable"),
        ("Hml7pTdWnf8", "Private video. If the owner of this video has granted you access, please sign in."),
        ("HtVdAasjOgU", "Sign in to confirm your age. This video may be inappropriate for some users."),
        (
            "HzlZ2AYy7Fk",
            "This video is available to this channel's members on level: Tested Premium (or any higher level). "
                + "Join this channel to get access to members-only content and other exclusive perks."
        ),
        ("yYr8q0y5Jfg", "Video unavailable. This video is not available"),
        (
            "no-network",
            "Unable to download API page: HTTPSConnection(host='www.youtube.com', port=443): "
                + "Failed to resolve 'www.youtube.com' ([Errno 8] nodename nor servname provided, or not known) "
                + "(caused by TransportError(\"HTTPSConnection(host='www.youtube.com', port=443): "
                + "Failed to resolve 'www.youtube.com' ([Errno 8] nodename nor servname provided, or not known)\"))"
        ),
    ])
    func keepsOnlyTheEssence(sample: String, message: String) async throws {
        let file = ProjectPaths.samples.appending(path: "errors/\(sample).json")
        let fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let errors = folder.url.appending(path: "errors")
        try #require(fields["stderr"] as? String).write(to: errors, atomically: true, encoding: .utf8)
        let ytDlp = try folder.makeYtDlp(script: "cat '\(errors.path)' >&2; echo null; exit \(fields["exitCode"]!)")

        let failure = await #expect(throws: YtDlpFailure.self) {
            try await ytDlp.answer(for: VideoLink(videoID: sample))
        }

        #expect(failure == YtDlpFailure(exitCode: 1, message: message))
    }

    @Test("Ошибки во время скачивания разбираются так же", arguments: [
        (
            "ERROR: unable to download video data: HTTP Error 403: Forbidden",
            "unable to download video data: HTTP Error 403: Forbidden"
        ),
        ("ERROR: [Errno 28] No space left on device", "[Errno 28] No space left on device"),
        ("ERROR: [Errno 2] No such file: 'a.mp4'", "[Errno 2] No such file: 'a.mp4'"),
        ("WARNING: ERROR: нет\nERROR: раз\n  подробности\nERROR: [youtube] -kxepo4v5ng: два\n", "раз\nдва"),
        (
            "ERROR: [youtube] a: No video formats found!; please report this issue on  https://example.com , filling out",
            "No video formats found!"
        ),
        (
            "ERROR: [youtube] a: Sign in to confirm you’re not a bot. Use --cookies-from-browser or --cookies for it",
            "Sign in to confirm you’re not a bot."
        ),
    ])
    func understandsOtherErrors(errors: String, message: String) {
        #expect(YtDlpFailure(.init(exitCode: 1, output: "", errors: errors)).message == message)
    }

    @Test("Если yt-dlp сломался сам, в ошибке остаётся конец его вывода")
    func explainsACrash() {
        let trace = (1...50).map { "  строка \($0)" }.joined(separator: "\n")
        let crash = YtDlpFailure(.init(exitCode: 1, output: "", errors: "Traceback:\n\(trace)\nKeyError: 'x'\n"))
        #expect(crash.message.hasSuffix("KeyError: 'x'"))
        #expect(crash.message.count < 200)

        let silent = YtDlpFailure(.init(exitCode: 137, output: "", errors: ""))
        #expect(silent.exitCode == 137)
        #expect(!silent.message.isEmpty)
    }
}
