import FlownloadCore
import FlownloadUI
import Foundation

/// Состояние окна, которое нужно снять.
struct Scene {
    let name: String
    var service = StillVideoService()
    var isFirstLaunch = false
    var newRelease: AppRelease?
    var folder = URL.downloadsDirectory
    /// Что сделал человек, чтобы окно оказалось в этом состоянии.
    let prepare: (ScreenModel) async -> Void

    /// Все состояния окна в том порядке, в котором их видит человек.
    static func all(in language: AppLanguage) -> [Scene] {
        func video(_ video: DemoVideo) -> VideoDetails { video.details(in: language) }
        func file(_ video: DemoVideo, _ quality: String) -> URL {
            URL.downloadsDirectory.appending(path: "\(video.details(in: language).title.replacing(": ", with: " - ")) (\(quality)).mp4")
        }
        let half = DownloadProgress(stage: .downloading, fraction: 0.45, secondsLeft: 118)
        let almost = DownloadProgress(stage: .downloading, fraction: 0.96, secondsLeft: 7)
        let converting = DownloadProgress(stage: .converting, fraction: 0.27, secondsLeft: 3_900)

        return [
            Scene(name: "01-reminder", isFirstLaunch: true) { _ in },
            Scene(name: "02-start") { _ in },
            Scene(name: "03-looking-up") { await $0.open(.ordinary) },
            Scene(name: "04-card", service: .init(video: .success(video(.ordinary)))) { await $0.open(.ordinary) },
            Scene(name: "05-card-60fps", service: .init(video: .success(video(.detailed)))) { await $0.open(.detailed) },
            Scene(name: "06-card-vlc", service: .init(video: .success(video(.detailed)))) {
                await $0.open(.detailed)
                $0.quality = "2160p60"
            },
            Scene(name: "07-card-vlc-convert", service: .init(video: .success(video(.detailed)))) {
                await $0.open(.detailed)
                $0.quality = "4320p60"
                $0.convertsForQuickTime = true
            },
            Scene(name: "08-card-sound-only", service: .init(video: .success(video(.ordinary)))) {
                await $0.open(.ordinary)
                $0.sound = .soundOnly
            },
            Scene(name: "09-card-no-sound", service: .init(video: .success(video(.silent)))) { await $0.open(.silent) },
            Scene(name: "10-card-shorts", service: .init(video: .success(video(.vertical)))) { await $0.open(.vertical) },
            Scene(name: "11-card-long-title", service: .init(video: .success(video(.bare)))) { await $0.open(.bare) },
            Scene(
                name: "11-card-long-folder", service: .init(video: .success(video(.ordinary))),
                folder: URL(filePath: "/Volumes/Диск/Видео из поездок по Кольскому полуострову, лето и осень 2026 года")
            ) { await $0.open(.ordinary) },
            Scene(name: "12-download-start", service: .init(video: .success(video(.ordinary)))) {
                await $0.open(.ordinary)
                $0.download()
                // К моменту снимка бегущая полоса успевает дойти до середины.
                try? await Task.sleep(for: .milliseconds(350))
            },
            Scene(name: "13-download", service: .init(video: .success(video(.ordinary)), progress: half)) {
                await $0.open(.ordinary)
                $0.download()
            },
            Scene(name: "14-almost-downloaded", service: .init(video: .success(video(.detailed)), progress: almost)) {
                await $0.open(.detailed)
                $0.quality = "2160p60"
                $0.convertsForQuickTime = true
                $0.download()
            },
            Scene(name: "14-converting", service: .init(video: .success(video(.detailed)), progress: converting)) {
                await $0.open(.detailed)
                $0.quality = "2160p60"
                $0.convertsForQuickTime = true
                $0.download()
            },
            Scene(name: "15-finished", service: .init(video: .success(video(.ordinary)), file: .success(file(.ordinary, "1080p")))) {
                await $0.open(.ordinary)
                $0.download()
            },
            Scene(name: "16-finished-long-title", service: .init(video: .success(video(.bare)), file: .success(file(.bare, "1080p")))) {
                await $0.open(.bare)
                $0.download()
            },
            Scene(name: "17-error-playlist") { $0.paste("https://www.youtube.com/playlist?list=PL6B3937A5D230E335") },
            Scene(name: "17-error-no-link") { $0.paste("1080p") },
            Scene(name: "17-error-other-site") { $0.paste("https://commons.wikimedia.org/wiki/File:Big_Buck_Bunny_4K.webm") },
            Scene(name: "17-error-not-video") { $0.paste("https://www.youtube.com/feed/history") },
            Scene(name: "18-error-no-internet", service: .init(video: .failure(.noInternet))) { await $0.open(.ordinary) },
            Scene(name: "19-error-bot-check", service: .init(video: .failure(.botCheck))) { await $0.open(.ordinary) },
            Scene(name: "20-error-download", service: .init(video: .success(video(.detailed)), file: .failure(.diskFull))) {
                await $0.open(.detailed)
                $0.download()
            },
            lookupError("unavailable", .unavailable), lookupError("private", .privateVideo),
            lookupError("age", .ageRestricted), lookupError("members", .membersOnly), lookupError("paid", .paid),
            lookupError("country", .blockedInCountry), lookupError("live", .live),
            lookupError("unexpected", .unexpected(details: "")),
            Scene(name: "20-error-folder", service: .init(video: .success(video(.ordinary)), file: .failure(.folderUnavailable))) {
                await $0.open(.ordinary)
                $0.download()
            },
            Scene(name: "21-new-version", newRelease: AppRelease(version: "1.1.0", page: URL(string: "https://github.com")!)) { _ in },
        ]
    }

    private static func lookupError(_ name: String, _ problem: Problem) -> Scene {
        Scene(name: "19-error-\(name)", service: .init(video: .failure(problem))) { await $0.open(.ordinary) }
    }

    var services: ScreenServices {
        ScreenServices(
            video: service,
            readLink: LinkReader.videoLink,
            message: \.message,
            folder: { folder },
            askForFolder: { _ in nil },
            rememberFolder: { _ in },
            showInFinder: { _ in },
            newRelease: { newRelease },
            openPage: { _ in },
            wasRightsReminderShown: { !isFirstLaunch },
            rememberRightsReminder: {}
        )
    }
}

/// Служба, которая отвечает сразу и замирает на нужном месте: чего ей не дали, того окно так и не дождётся.
nonisolated struct StillVideoService: VideoService {
    var video: Result<VideoDetails, Problem>?
    var progress: DownloadProgress?
    var file: Result<URL, Problem>?

    func details(for link: VideoLink) async throws -> VideoDetails {
        try await answer(video)
    }

    func download(_ request: DownloadRequest, onProgress: @escaping @Sendable (DownloadProgress) -> Void) async throws -> URL {
        if let progress { onProgress(progress) }
        return try await answer(file)
    }

    private func answer<Value>(_ result: Result<Value, Problem>?) async throws -> Value {
        guard let result else {
            try await Task.sleep(for: .seconds(600))
            throw CancellationError()
        }
        return try result.get()
    }
}

private extension ScreenModel {
    /// Вставляет ссылку и ждёт, пока на неё ответят.
    func open(_ video: DemoVideo) async {
        paste("https://youtu.be/\(video.link.videoID)")
        try? await Task.sleep(for: .milliseconds(50))
    }
}
