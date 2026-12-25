import Foundation

/// Всё приложение, кроме окна: настоящие части, соединённые друг с другом.
public struct AppParts: Sendable {
    /// Узнаёт о видео и скачивает его.
    public let video: VideoDownloader
    private let library: YtDlpLibrary
    private let workFolders: WorkFolders

    /// Приложение, которое берёт программы из себя, а свои файлы держит там, где положено на Mac.
    public init() {
        // По этому имени macOS различает приложения, поэтому папку с таким названием не займёт никто другой.
        let name = Bundle.main.bundleIdentifier ?? "Flownload"
        self.init(
            programs: .bundled,
            support: .applicationSupportDirectory.appending(path: name),
            caches: .cachesDirectory.appending(path: name),
            defaults: .standard
        )
    }

    /// - Parameters:
    ///   - support: здесь лежат свежие версии yt-dlp.
    ///   - caches: здесь лежат временные файлы Deno.
    init(programs: HelperPrograms, support: URL, caches: URL, defaults: UserDefaults) {
        let library = YtDlpLibrary(
            bundled: programs.ytDlp.deletingLastPathComponent(), updates: support.appending(path: "yt-dlp")
        )
        self.init(programs: programs, caches: caches, defaults: defaults, library: library)
    }

    init(programs: HelperPrograms, caches: URL, defaults: UserDefaults, library: YtDlpLibrary) {
        self.library = library
        workFolders = WorkFolders(defaults: defaults)
        video = VideoDownloader(
            ytDlp: YtDlp(program: library.program, deno: programs.deno, cacheFolder: caches.appending(path: "deno")),
            ffmpeg: FFmpeg(program: programs.ffmpeg),
            workFolders: workFolders
        )
    }

    /// Убирает остатки прошлых запусков, а потом следит, чтобы yt-dlp был свежим. Работает, пока задачу не отменят.
    public func keepInOrder() async {
        removeLeftovers()
        await YtDlpSchedule(update: library.update).run()
    }

    func removeLeftovers() {
        workFolders.removeAbandoned()
        library.removeLeftovers()
    }
}
