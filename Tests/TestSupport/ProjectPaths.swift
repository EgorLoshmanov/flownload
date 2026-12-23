import Foundation

/// Пути внутри проекта, которые нужны тестам.
public enum ProjectPaths {
    public static let root = URL(filePath: #filePath)
        .deletingLastPathComponent()  // TestSupport
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()

    /// Исходный код приложения.
    public static let sources = root.appending(path: "Sources")
    /// Сохранённые ответы YouTube.
    public static let samples = root.appending(path: "samples/youtube")
    /// yt-dlp, Deno и ffmpeg. Папки нет, пока программы не скачаны и не собраны.
    public static let helpers = root.appending(path: "downloads/helpers")

    /// Все файлы Swift в указанной папке.
    public static func swiftFiles(in folder: URL) -> [URL] {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        return (files?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
    }
}
