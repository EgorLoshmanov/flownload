/// yt-dlp не справился.
public struct YtDlpFailure: Error, Equatable {
    /// Код выхода. Если yt-dlp закончил без ошибки, но ответ не прочитался, это 0, а если не запустился, 127.
    public let exitCode: Int32
    /// Что случилось, словами yt-dlp, без служебных пометок и советов для командной строки.
    public let message: String

    public init(exitCode: Int32, message: String) {
        self.exitCode = exitCode
        self.message = message
    }

    /// Оставляет от вывода yt-dlp строки `ERROR`, а если их нет, последние строки.
    public init(_ outcome: ExternalProgram.Outcome) {
        let lines = outcome.errors.split(whereSeparator: \.isNewline)
        var reasons = lines.filter { $0.hasPrefix("ERROR: ") }.map { line in
            line.dropFirst("ERROR: ".count)
                .trimmingPrefix(#/\[youtube[\w:]*\] [\w-]+: /#)
                .replacing(#/(; please report this issue on| Use --cookies).*/#, with: "")
        }
        if reasons.isEmpty { reasons = lines.suffix(3) }
        let message = reasons.joined(separator: "\n")
        self.init(
            exitCode: outcome.exitCode,
            message: message.isEmpty ? "yt-dlp exited with code \(outcome.exitCode)" : message
        )
    }
}
