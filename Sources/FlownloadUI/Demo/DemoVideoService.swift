import FlownloadCore
import Foundation

/// Изображает настоящую службу: отвечает не сразу, «скачивает» несколько секунд и создаёт пустой файл.
///
/// Файл появляется во временной папке, а не в выбранной, чтобы учебный режим ничего не оставлял в «Загрузках».
nonisolated struct DemoVideoService: VideoService {
    let language: AppLanguage

    func details(for link: VideoLink) async throws -> VideoDetails {
        try await Task.sleep(for: .seconds(1.5))
        return try await DemoVideo.video(for: link).details(in: language)
    }

    func download(_ request: DownloadRequest, onProgress: @escaping @Sendable (DownloadProgress) -> Void) async throws -> URL {
        let video = try DemoVideo.video(for: request.video.link)
        let stages: [DownloadProgress.Stage] = request.convertForQuickTime ? [.downloading, .converting] : [.downloading]
        try await Task.sleep(for: .seconds(1))
        for stage in stages {
            for percent in 0...100 {
                let secondsLeft = percent < 5 ? nil : (100 - percent) / 12
                onProgress(DownloadProgress(stage: stage, fraction: Double(percent) / 100, secondsLeft: secondsLeft))
                try await Task.sleep(for: .milliseconds(80))
                if video == .failing, percent == 60 { throw Problem.diskFull }
            }
        }
        return try save(request)
    }

    private func save(_ request: DownloadRequest) throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "Flownload-demo", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let title = request.video.title.replacing(": ", with: " - ")
        let name = if let quality = request.quality { "\(title) (\(quality.label)).mp4" } else { "\(title).m4a" }
        let file = folder.appending(path: name)
        try Data().write(to: file)
        return file
    }
}
