import Foundation

/// Маленький диск в файле, который ведёт себя как настоящая флешка. В Finder он не появляется и никому не мешает.
///
/// Диск держит отдельный сценарий. Когда тест закрывает канал, сценарий отключает диск и удаляет файл.
/// Если тесты упали или их прервали, канал закрывает сама система, поэтому диск исчезает всегда.
final class TestDisk: @unchecked Sendable {
    enum Format: String, CaseIterable, Sendable {
        case exFAT = "ExFAT"
        case fat32 = "MS-DOS FAT32"
        case macOS = "HFS+"
    }

    struct AttachFailure: Error {}

    private let disk: URL
    private let script = Process()
    private let leash = Pipe()

    /// Подключает диск, выполняет проверку и отключает его, даже если проверка бросила ошибку.
    static func use<Value: Sendable>(_ format: Format, check: (TestDisk) async throws -> Value) async throws -> Value {
        let disk = try await inBackground { try TestDisk(format) }
        do {
            let value = try await check(disk)
            try await disk.eject()
            return value
        } catch {
            try await disk.eject()
            throw error
        }
    }

    /// Создаёт на диске новую пустую папку.
    func makeFolder() throws -> URL {
        let folder = disk.appending(path: "Видео \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    private init(_ format: Format) throws {
        let place = FileManager.default.temporaryDirectory.appending(path: "flownload-tests-disk-\(UUID().uuidString)")
        disk = place.appending(path: "disk")
        let answer = Pipe()
        script.executableURL = URL(filePath: "/bin/bash")
        script.arguments = ["-c", Self.program, "bash", place.path, format.rawValue]
        script.standardInput = leash
        script.standardOutput = answer
        try script.run()
        guard try answer.fileHandleForReading.read(upToCount: 5) == Data("ready".utf8) else { throw AttachFailure() }
    }

    private func eject() async throws {
        try await inBackground { [self] in
            try leash.fileHandleForWriting.close()
            script.waitUntilExit()
        }
    }

    private static let program = """
        trap '' INT TERM HUP PIPE
        image="$1/image.dmg"
        disk="$1/disk"
        mkdir "$1" "$disk" &&
            hdiutil create -quiet -size 40m -fs "$2" -volname Flownload -o "$image" &&
            hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$disk" "$image" &&
            printf ready || printf error
        cat
        hdiutil detach -quiet "$disk" || hdiutil detach -quiet -force "$disk"
        rm -f "$image"
        rmdir "$disk" "$1"
        """
}

/// Ждёт в отдельном потоке, чтобы не задерживать остальные тесты.
func inBackground<Value: Sendable>(_ work: @escaping @Sendable () throws -> Value) async throws -> Value {
    try await withCheckedThrowingContinuation { continuation in
        Thread.detachNewThread { continuation.resume(with: Result(catching: work)) }
    }
}
