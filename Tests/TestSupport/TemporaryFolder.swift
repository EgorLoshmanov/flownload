import Foundation

/// Временная папка, которая удаляется вместе с объектом.
public final class TemporaryFolder: Sendable {
    public let url: URL

    public init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "flownload-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    /// Создаёт подставную программу: сценарий командной строки вместо yt-dlp или ffmpeg.
    public func makeProgram(named name: String = "program", script: String) throws -> URL {
        let program = url.appending(path: name)
        try Data(("#!/bin/bash\n" + script + "\n").utf8).write(to: program)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
        return program
    }

    /// Имена всего, что лежит в папке.
    public func contents() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
    }
}
