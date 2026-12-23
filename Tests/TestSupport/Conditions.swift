import Foundation
import Testing

extension Trait where Self == ConditionTrait {
    /// Тест обращается к YouTube или GitHub, поэтому запускается только по просьбе: `FLOWNLOAD_ONLINE=1 scripts/test.sh`.
    public static var online: Self {
        .enabled(
            if: ProcessInfo.processInfo.environment["FLOWNLOAD_ONLINE"] == "1",
            "Нужен интернет: FLOWNLOAD_ONLINE=1 scripts/test.sh"
        )
    }

    /// Тесту нужны настоящие программы из downloads/helpers, например `.needs("ffmpeg", "yt-dlp/yt-dlp_macos")`.
    public static func needs(_ programs: String...) -> Self {
        .enabled(
            if: programs.allSatisfy {
                FileManager.default.isExecutableFile(atPath: ProjectPaths.helpers.appending(path: $0).path)
            },
            "В downloads/helpers нет нужных программ: \(programs.joined(separator: ", "))"
        )
    }
}
