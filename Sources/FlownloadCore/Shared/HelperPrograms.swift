import Foundation

/// Где лежат программы, которыми пользуется приложение.
public struct HelperPrograms: Equatable, Sendable {
    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    public var ytDlp: URL { folder.appending(path: "yt-dlp/yt-dlp_macos") }
    public var deno: URL { folder.appending(path: "deno") }
    public var ffmpeg: URL { folder.appending(path: "ffmpeg") }

    /// Названия программ, которых нет на месте.
    public var missing: [String] {
        [("yt-dlp", ytDlp), ("deno", deno), ("ffmpeg", ffmpeg)]
            .filter { !FileManager.default.isExecutableFile(atPath: $0.1.path) }
            .map { $0.0 }
    }

    /// Программы внутри приложения: Flownload.app/Contents/Resources/Helpers.
    public static var bundled: HelperPrograms {
        HelperPrograms(folder: (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appending(path: "Helpers"))
    }
}
