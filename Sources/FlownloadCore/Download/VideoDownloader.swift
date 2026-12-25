import Foundation
import os

/// Скачивает видео: берёт с YouTube картинку и звук, соединяет их и сохраняет готовый файл в папку человека.
public struct VideoDownloader: VideoService {
    /// Сколько раз за одну загрузку можно попросить у YouTube новые ссылки.
    private static let renewalLimit = 5

    private let ytDlp: YtDlp
    private let ffmpeg: FFmpeg
    private let workFolders: WorkFolders
    /// Последний ответ о видео: по нему можно скачивать без нового вопроса к YouTube.
    /// Хранится только в памяти, потому что внутри есть адрес человека в интернете.
    private let lastAnswer = OSAllocatedUnfairLock<(link: VideoLink, answer: YtDlpAnswer)?>(initialState: nil)

    /// Сколько секунд может не приходить ничего нового. Если дольше, считается, что связь пропала.
    var silence = 30.0
    /// Сколько секунд ждать после обрыва, прежде чем попробовать снова.
    var pause = 1.0

    public init(ytDlp: YtDlp, ffmpeg: FFmpeg, workFolders: WorkFolders = WorkFolders()) {
        self.ytDlp = ytDlp
        self.ffmpeg = ffmpeg
        self.workFolders = workFolders
    }

    public func details(for link: VideoLink) async throws -> VideoDetails {
        try await explainingFailures {
            let video = VideoDetails(link: link, answer: try await ask(about: link))
            if video.qualities.isEmpty, video.audioFormatID == nil {
                throw Problem.unexpected(details: "В ответе YouTube нет ни картинки, ни звука")
            }
            return video
        }
    }

    public func download(
        _ request: DownloadRequest, onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> URL {
        try Task.checkCancellation()
        // Пока идёт загрузка, Mac сам не засыпает, а macOS не притормаживает приложение.
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Flownload: downloading a video")
        defer { ProcessInfo.processInfo.endActivity(activity) }

        let folder = SaveFolder(url: request.folder)
        try folder.check()
        folder.removeLeftovers()
        if let bytes = request.video.bytes(quality: request.quality, sound: request.sound) {
            // Сначала скачиваются части, а потом из них собирается готовый файл такого же размера.
            try folder.checkRoom(for: [bytes, bytes])
        }

        onProgress(DownloadProgress(stage: .downloading, fraction: 0, secondsLeft: nil))
        do {
            return try await explainingFailures {
                try await workFolders.use(near: request.folder) { work in
                    let (plan, parts) = try await loadParts(of: request, to: work, onProgress: onProgress)
                    let file = try await makeFile(
                        from: parts, by: plan, seconds: request.video.seconds, in: work, onProgress: onProgress
                    )
                    return try save(file, for: request, in: folder)
                }
            }
        } catch Problem.unexpected(let details) {
            // Если посреди загрузки вынуть флешку, yt-dlp и ffmpeg скажут об этом каждый по-своему. Проще проверить саму папку.
            try folder.check()
            throw Problem.unexpected(details: details)
        }
    }

    // MARK: Шаги загрузки

    /// Скачивает картинку и звук.
    ///
    /// Ссылки на них живут 6 часов и перестают работать, если у человека сменился адрес в интернете, например включился VPN.
    /// Тогда приложение спрашивает YouTube заново и продолжает с того же места.
    private func loadParts(
        of request: DownloadRequest, to folder: URL, onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> (DownloadPlan, [URL]) {
        let link = request.video.link
        let transfer = FileTransfer(ytDlp: ytDlp, folder: folder, silence: silence, pause: pause, onProgress: onProgress)
        var answer: YtDlpAnswer
        if let last = lastAnswer.withLock({ $0 }), last.link == link {
            answer = last.answer
        } else {
            answer = try await ask(about: link)
        }

        var renewals = 0
        var downloaded = -1.0
        while true {
            let plan = try DownloadPlan(for: request, from: answer)
            do {
                return (plan, try await transfer.load(plan.formats, from: answer))
            } catch let failure as YtDlpFailure {
                // Если с новыми ссылками не скачалось ничего, дело не в них, и спрашивать ещё раз незачем.
                guard failure.message.contains("HTTP Error"), renewals < Self.renewalLimit, transfer.downloaded > downloaded
                else { throw failure }
                renewals += 1
                downloaded = transfer.downloaded
                answer = try await ask(about: link)
            }
        }
    }

    /// Собирает из скачанных частей файл, который нужен человеку.
    private func makeFile(
        from parts: [URL], by plan: DownloadPlan, seconds: Int?, in folder: URL,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> URL {
        let joined = folder.appending(path: "joined.\(plan.fileExtension)")
        try await ffmpeg.run(plan.command(from: parts, to: joined), seconds: seconds.map(Double.init)) { _, secondsLeft in
            // Большой файл на флешке собирается минутами, поэтому видно, сколько осталось. Обычно это меньше секунды.
            onProgress(DownloadProgress(stage: .downloading, fraction: TransferState.limit, secondsLeft: secondsLeft ?? 1))
        }
        onProgress(DownloadProgress(stage: .downloading, fraction: 1, secondsLeft: 0))
        guard plan.convertsVideo else { return joined }

        // Части больше не нужны, а место для преобразования пригодится.
        for part in parts { try? FileManager.default.removeItem(at: part) }
        let converted = folder.appending(path: "converted.mp4")
        try await QuickTimeConverter(ffmpeg: ffmpeg).convert(joined, to: converted, onProgress: onProgress)
        return converted
    }

    private func save(_ file: URL, for request: DownloadRequest, in folder: SaveFolder) throws -> URL {
        // ffmpeg мог успеть закончить уже после отмены.
        try Task.checkCancellation()
        let name = FileName.make(
            title: request.video.title, videoID: request.video.link.videoID, quality: request.quality?.label,
            fileExtension: file.pathExtension
        )
        do {
            return try folder.save(file, as: name)
        } catch {
            // На другой диск файл копируется долго, и отменить могли в это время.
            try Task.checkCancellation()
            throw error
        }
    }

    // MARK: Вопросы к YouTube

    private func ask(about link: VideoLink) async throws -> YtDlpAnswer {
        let answer = try await ytDlp.answer(for: link)
        try answer.check(for: link)
        lastAnswer.withLock { $0 = (link, answer) }
        return answer
    }

    /// Превращает ошибку yt-dlp в `Problem`.
    private func explainingFailures<Value>(_ work: () async throws -> Value) async throws -> Value {
        do {
            return try await work()
        } catch let failure as YtDlpFailure {
            throw Problem(failure)
        }
    }
}
