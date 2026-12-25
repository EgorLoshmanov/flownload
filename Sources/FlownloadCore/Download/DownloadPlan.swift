import Foundation

/// Какие файлы YouTube нужны для загрузки и что из них сделать.
struct DownloadPlan {
    private let picture: YtDlpFormat?
    private let sound: YtDlpFormat?
    /// Нужно ли преобразовать видео для QuickTime.
    let convertsVideo: Bool
    private let encodesSound: Bool

    var formats: [YtDlpFormat] { [picture, sound].compactMap { $0 } }
    var fileExtension: String { picture == nil ? "m4a" : "mp4" }

    /// Номера форматов верны только внутри своего ответа, поэтому качество и озвучка каждый раз ищутся в нём заново.
    init(for request: DownloadRequest, from answer: YtDlpAnswer) throws(Problem) {
        let video = VideoDetails(link: request.video.link, answer: answer)
        func format(_ id: String?, _ name: String) throws(Problem) -> YtDlpFormat {
            if let format = answer.formats.first(where: { $0.id == id }) { return format }
            throw .unexpected(details: "В ответе YouTube нет того, что выбрано: \(name)")
        }

        let quality = request.quality
        let option = video.qualities.first { $0.label == quality?.label }
        let picture = request.sound == .soundOnly ? nil : try format(option?.videoFormatID, quality?.label ?? "качество")
        let sound = request.sound == .withoutSound ? nil : try format(video.audioFormatID, "звук")

        // До 1080p включительно готовый файл обязан открываться в QuickTime. Выше об этом просят галочкой.
        let mustOpen = quality.map { $0.lines <= 1080 } ?? true
        let convertsVideo = picture?.opensInQuickTime == false && (mustOpen || request.convertForQuickTime)
        self.picture = picture
        self.sound = sound
        self.convertsVideo = convertsVideo
        // Когда преобразуется видео, вместе с ним преобразуется и звук.
        encodesSound = sound?.opensInQuickTime == false && mustOpen && !convertsVideo
    }

    /// Команда для ffmpeg, которая собирает из скачанных файлов один. Картинка не перекодируется.
    /// - Parameter files: файлы в том же порядке, что и `formats`
    func command(from files: [URL], to result: URL) -> [String] {
        let streams = picture == nil ? ["0:a:0"] : sound == nil ? ["0:v:0"] : ["0:v:0", "1:a:0"]
        return files.flatMap { ["-i", $0.path] } + streams.flatMap { ["-map", $0] }
            + ["-c", "copy"] + (encodesSound ? ["-c:a", "aac", "-b:a", "192k"] : []) + [result.path]
    }
}
