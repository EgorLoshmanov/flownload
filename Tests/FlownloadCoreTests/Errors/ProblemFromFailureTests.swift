@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признаки 7.1–7.5: по словам yt-dlp приложение узнаёт, что случилось.
struct ProblemFromFailureTests {
    @Test("7.1–7.3. Настоящие ошибки из samples/youtube/errors", arguments: [
        ("Crd8hmWsxqQ", Problem.unavailable), ("Hml7pTdWnf8", .privateVideo), ("HtVdAasjOgU", .ageRestricted),
        ("HzlZ2AYy7Fk", .membersOnly), ("yYr8q0y5Jfg", .unavailable), ("no-network", .noInternet),
    ])
    func savedErrors(sample: String, problem: Problem) throws {
        let file = ProjectPaths.samples.appending(path: "errors/\(sample).json")
        let fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let errors = try #require(fields["stderr"] as? String)

        #expect(Problem(YtDlpFailure(.init(exitCode: 1, output: "", errors: errors))) == problem)
    }

    @Test("7.1, 7.2, 7.5. Другие ответы YouTube: тексты взяты из кода yt-dlp", arguments: [
        (Problem.botCheck, [
            "Sign in to confirm you’re not a bot. This helps protect our community. Learn more",
            "Sign in to confirm you're not a bot.",
            "Video unavailable. YouTube is requiring a captcha challenge before playback",
            "This content isn't available, try again later. The current session has been rate-limited by YouTube for up to an hour.",
            "Unable to download API page: HTTP Error 429: Too Many Requests (caused by <HTTPError 429: Too Many Requests>)",
        ]),
        (.privateVideo, ["This video is private", "Video unavailable. This video is private"]),
        (.ageRestricted, ["This video may be inappropriate for some users."]),
        (.membersOnly, [
            "Join this channel to get access to members-only content like this video, and other exclusive perks.",
        ]),
        (.paid, ["This video requires payment to watch", "This video is only available to Music Premium members"]),
        (.blockedInCountry, [
            "Video unavailable. The uploader has not made this video available in your country\nThis video is available in Japan.",
            "Video unavailable. This video contains content from SME, who has blocked it in your country on copyright grounds",
        ]),
        (.live, ["This live event will begin in 4 days.", "Premieres in 5 hours", "Premiere will begin shortly"]),
        (.unavailable, [
            "Video unavailable",
            "Video unavailable. This video has been removed by the uploader",
            "This video has been removed for violating YouTube's Terms of Service",
            "This video is no longer available because the YouTube account associated with this video has been terminated.",
            "Video unavailable. This video contains content from SME, who has blocked it on copyright grounds",
            "This live stream recording is not available.",
            "This video is DRM protected",
        ]),
    ])
    func otherAnswers(problem: Problem, messages: [String]) {
        for message in messages { #expect(Problem(YtDlpFailure(exitCode: 1, message: message)) == problem, "\(message)") }
    }

    @Test("7.3. Нет связи: ошибки получены от настоящего yt-dlp, когда ему мешали", arguments: [
        "Unable to download API page: www.youtube.com did not answer (URLError -1001)",
        "Unable to download API page: HTTPSConnectionPool(host='www.youtube.com', port=443): Read timed out. (read timeout=1.0) "
            + "(caused by TransportError(\"HTTPSConnectionPool(host='www.youtube.com', port=443): Read timed out.\"))",
        "Unable to download API page: ('Connection aborted.', ConnectionResetError(54, 'Connection reset by peer')) "
            + "(caused by TransportError(\"('Connection aborted.', ConnectionResetError(54, 'Connection reset by peer'))\"))",
        "Unable to download API page: [SSL: WRONG_VERSION_NUMBER] wrong version number (_ssl.c:1147) "
            + "(caused by SSLError('[SSL: WRONG_VERSION_NUMBER] wrong version number (_ssl.c:1147)'))",
        "Unable to download API page: ('Unable to connect to proxy', OSError('Tunnel connection failed: 403 Forbidden')) "
            + "(caused by ProxyError(\"('Unable to connect to proxy', OSError('Tunnel connection failed: 403 Forbidden'))\"))",
        "unable to download video data: [SSL: CERTIFICATE_VERIFY_FAILED] certificate verify failed (_ssl.c:1147)",
    ])
    func noConnection(message: String) {
        #expect(Problem(YtDlpFailure(exitCode: 1, message: message)) == .noInternet)
    }

    @Test("7.4. Диск: места нет или такой большой файл на него не записать", arguments: [
        ("Unable to download video: [Errno 28] No space left on device", Problem.diskFull),
        ("unable to write data: [Errno 69] Disc quota exceeded", .diskFull),
        ("unable to write data: [Errno 27] File too large", .folderUnavailable),
    ])
    func disk(message: String, problem: Problem) {
        #expect(Problem(YtDlpFailure(exitCode: 1, message: message)) == problem)
    }

    @Test("Остальное приложение не угадывает, а слова yt-dlp остаются для разработчика", arguments: [
        "unable to download video data: HTTP Error 403: Forbidden",
        "Unable to download API page: HTTP Error 503: Service Unavailable (caused by <HTTPError 503: Service Unavailable>)",
        "Requested format is not available. Use --list-formats for a list of available formats",
        "The following content is not available on this app. Watch on the latest version of YouTube",
        "This video is not available on this app. Watch on the latest version of YouTube",
        "No video formats found!", "The page needs to be reloaded.", "yt-dlp: No such file or directory", "KeyError: 'x'",
    ])
    func unknown(message: String) {
        #expect(Problem(YtDlpFailure(exitCode: 1, message: message)) == .unexpected(details: message))
    }
}
