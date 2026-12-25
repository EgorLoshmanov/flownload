import Foundation
import System

/// Папка, куда сохраняются готовые файлы.
public struct SaveFolder: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// Убеждается, что в папку можно записать файл. Иначе бросает `Problem.folderUnavailable` или `.diskFull`.
    public func check() throws(Problem) {
        let trial = temporaryPath()
        defer { unlink(trial) }
        do {
            // На заполненном диске пустой файл ещё создаётся, а записать в него уже ничего нельзя. Поэтому пишем мегабайт.
            let file = try Self.create(trial)
            try file.closeAfter { _ = try file.writeAll([UInt8](repeating: 0, count: 1 << 20)) }
        } catch {
            throw Self.problem(for: error)
        }
    }

    /// Переносит готовый файл в папку. Если имя занято, добавляет номер: «Название (1080p) 2.mp4». Возвращает новое место файла.
    ///
    /// Если папка на другом диске, файл копируется, и это может занять минуты. Когда задачу отменяют или случается ошибка,
    /// копия удаляется, а исходный файл остаётся на месте.
    public func save(_ file: URL, as name: String) throws(Problem) -> URL {
        guard access(file.path, R_OK) == 0 else { throw .unexpected(details: "Нет файла \(file.path)") }
        do {
            if movesWithoutReplacing {
                do { return try move(file.path, as: name) } catch Errno.improperLink {}
            }
            // Папка на другом диске. Пока копия не закончена, она лежит там под скрытым именем.
            let copy = temporaryPath()
            defer { unlink(copy) }
            try Self.copy(file.path, to: copy)
            let saved = try move(copy, as: name)
            unlink(file.path)
            return saved
        } catch {
            throw Self.problem(for: error)
        }
    }

    /// Удаляет временные файлы, которые остались, потому что компьютер выключился посреди сохранения.
    func removeLeftovers() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        for name in names where name.hasPrefix(Self.temporaryPrefix) {
            let path = url.path + "/" + name
            var file = stat()
            // Файлом, который изменился недавно, может пользоваться вторая открытая копия приложения.
            // Папку с таким именем создало не приложение, и `unlink` её не тронет.
            if lstat(path, &file) == 0, time(nil) - file.st_mtimespec.tv_sec > 3600 { unlink(path) }
        }
    }

    /// Убеждается, что на диске поместятся файлы таких размеров. Иначе бросает `Problem.diskFull`,
    /// а если такие большие файлы диск не хранит вообще, то `.folderUnavailable`: поможет только другая папка.
    func checkRoom(for files: [Int64]) throws(Problem) {
        let disk = try? URL(filePath: url.path).resourceValues(forKeys: [
            .volumeMaximumFileSizeKey, .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ])
        // Например, на флешку с FAT32 не записать файл от 4 ГБ.
        if let limit = disk?.volumeMaximumFileSize, limit > 0, files.contains(where: { $0 > limit }) { throw .folderUnavailable }
        // Второе число учитывает то, что macOS удалит сама, если понадобится место. Но для флешек оно всегда равно нулю.
        let free = max(Int64(disk?.volumeAvailableCapacity ?? 0), disk?.volumeAvailableCapacityForImportantUsage ?? 0)
        // Нули в обоих числах означают, что о диске ничего не известно.
        if free > 0, files.reduce(0, +) > free { throw .diskFull }
    }

    /// Переносит файл внутри диска под первое свободное имя.
    private func move(_ file: String, as name: String) throws -> URL {
        var name = name
        var number = 1
        while true {
            let candidate = number == 1 ? name : FileName.numbered(name, number)
            do {
                // Путь собираем сами: URL записал бы «й» и «ё» по частям, а такие имена портятся на других компьютерах.
                try moveWithoutReplacing(file, to: url.path + "/" + candidate)
                return url.appending(component: candidate, directoryHint: .notDirectory)
            } catch Errno.fileExists where number < FileName.lastNumber {
                number += 1
            } catch Errno.illegalByteSequence {
                let accepted = replacingUnknownCharacters(in: name)
                if accepted == name { throw Errno.illegalByteSequence }
                name = accepted
            }
        }
    }

    /// Проверяет, свободно ли имя, и переносит файл одним неделимым действием. Поэтому чужой файл не пострадает,
    /// даже если появится в последний момент.
    private func moveWithoutReplacing(_ source: String, to target: String) throws {
        if movesWithoutReplacing {
            if renamex_np(source, target, UInt32(RENAME_EXCL)) == 0 { return }
            let error = Errno(rawValue: errno)
            if error != .notSupported { throw error }
        }
        // ExFAT и FAT32 так не умеют. Там имя сначала занимает пустой файл: создать его может только кто-то один.
        try Self.create(target).close()
        if rename(source, target) != 0 {
            let error = Errno(rawValue: errno)
            unlink(target)
            throw error
        }
    }

    /// Обещает ли диск переносить файл, только если имя свободно.
    private var movesWithoutReplacing: Bool {
        let values = try? URL(filePath: url.path).resourceValues(forKeys: [.volumeSupportsExclusiveRenamingKey])
        return values?.volumeSupportsExclusiveRenaming ?? true
    }

    /// Ставит подчёркивание вместо знаков, которых не знает диск: старая macOS не принимает эмодзи, появившиеся позже неё.
    private func replacingUnknownCharacters(in name: String) -> String {
        String(name.map { character in
            let trial = temporaryPath() + String(character)
            defer { unlink(trial) }
            do { try Self.create(trial).close() } catch Errno.illegalByteSequence { return "_" } catch {}
            return character
        })
    }

    /// Начало имени у всех временных файлов в папке человека: у пробного из `check()` и у недописанной копии из `save(_:as:)`.
    /// Точка прячет их в Finder. После ошибки и отмены они удаляются сами, но если компьютер внезапно выключится
    /// или диск отключат посреди копирования, файл останется. По этому началу его узнает `removeLeftovers()`.
    static let temporaryPrefix = ".flownload-"

    private func temporaryPath() -> String {
        url.path + "/" + Self.temporaryPrefix + UUID().uuidString
    }

    /// Создаёт файл, только если имя свободно.
    private static func create(_ path: String) throws -> FileDescriptor {
        try .open(path, .writeOnly, options: [.create, .exclusiveCreate], permissions: [.ownerReadWrite, .groupRead, .otherRead])
    }

    private static func copy(_ source: String, to target: String) throws {
        let input = try FileDescriptor.open(source, .readOnly)
        defer { try? input.close() }
        let output = try create(target)
        try output.closeAfter {
            // Место занимаем сразу: если его не хватит, человек узнает об этом до долгого копирования, а не в конце.
            var file = stat()
            if fstat(input.rawValue, &file) != 0 { throw Errno(rawValue: errno) }
            var space = fstore_t(
                fst_flags: UInt32(F_ALLOCATEALL), fst_posmode: F_PEOFPOSMODE, fst_offset: 0, fst_length: file.st_size, fst_bytesalloc: 0
            )
            if fcntl(output.rawValue, F_PREALLOCATE, &space) == -1, errno == ENOSPC || errno == EFBIG { throw Errno(rawValue: errno) }

            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1 << 20, alignment: 1)
            defer { buffer.deallocate() }
            while true {
                let count = try input.read(into: buffer)
                if count > 0 {
                    try output.writeAll(buffer[..<count])
                } else if fsync(output.rawValue) != 0 {
                    // Исходный файл скоро удалят, поэтому копия должна дойти до диска, а не ждать в памяти.
                    throw Errno(rawValue: errno)
                }
                if Task.isCancelled { throw Errno.canceled }
                if count == 0 { return }
            }
        }
    }

    private static func problem(for error: any Error) -> Problem {
        switch error {
        case Errno.noSpace, Errno.diskQuotaExceeded: .diskFull
        case Errno.fileExists, Errno.canceled: .unexpected(details: "\(error)")
        // Сюда попадает и файл от 4 ГБ, который не помещается на флешку с FAT32: поможет только другая папка.
        default: .folderUnavailable
        }
    }
}
