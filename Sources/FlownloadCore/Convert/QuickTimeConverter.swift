import Foundation

/// Преобразует видео так, чтобы его открывал QuickTime.
public struct QuickTimeConverter: Sendable {
    private let ffmpeg: FFmpeg

    public init(ffmpeg: FFmpeg) {
        self.ffmpeg = ffmpeg
    }

    /// Пишет преобразованное видео в `destination`. Исходный файл не меняется.
    /// Если преобразование отменили или оно не удалось, недописанного файла не остаётся.
    ///
    /// Бросает `CancellationError`, `Problem.diskFull` или `Problem.unexpected`. Если в `destination` уже есть файл,
    /// он остаётся как был, а функция бросает `Problem.unexpected`.
    public func convert(
        _ source: URL, to destination: URL, onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws {
        try Task.checkCancellation()
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw Problem.unexpected(details: "Такой файл уже есть: \(destination.path)")
        }

        let report = { @Sendable (fraction: Double, secondsLeft: Int?) in
            onProgress(DownloadProgress(stage: .converting, fraction: fraction, secondsLeft: secondsLeft))
        }
        report(0, nil)
        do {
            let details = try await ffmpeg.details(of: source)
            let command = Self.command(from: source, to: destination, encodesSound: details.hasOpusSound)
            try await ffmpeg.run(command, seconds: details.seconds, onProgress: report)
            if details.seconds == nil { report(1, 0) }
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    /// Зачем нужен каждый параметр, написано в Helpers/ffmpeg/README.md.
    private static func command(from source: URL, to destination: URL, encodesSound: Bool) -> [String] {
        ["-i", source.path, "-map", "0:v:0", "-map", "0:a:0?"]
            + ["-c:v", "hevc_videotoolbox", "-q:v", "70", "-prio_speed", "1", "-g", "60", "-tag:v", "hvc1"]
            + ["-fps_mode:v", "passthrough", "-enc_time_base:v", "demux"]
            + (encodesSound ? ["-c:a", "aac", "-b:a", "192k"] : ["-c:a", "copy"])
            // Формат указан явно, чтобы имя файла могло заканчиваться на что угодно.
            + ["-movflags", "+faststart", "-f", "mp4", destination.path]
    }
}
