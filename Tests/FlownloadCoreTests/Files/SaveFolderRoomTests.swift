@testable import FlownloadCore
import Foundation
import Testing

/// Поместятся ли файлы на диск: признак 7.4.
struct SaveFolderRoomTests {
    @Test("7.4. На системном диске место есть, но не бесконечное")
    func systemDisk() throws {
        let folder = SaveFolder(url: .temporaryDirectory)

        try folder.checkRoom(for: [])
        try folder.checkRoom(for: [1_000_000, 1_000_000])
        #expect(throws: Problem.diskFull) { try folder.checkRoom(for: [1 << 50, 1 << 50]) }
    }

    @Test("7.4. На флешке считаются все файлы вместе, а файл, который она не умеет хранить, просит другую папку", arguments: [
        (TestDisk.Format.exFAT, Problem.diskFull), (.fat32, .folderUnavailable),
    ])
    func flashDrive(format: TestDisk.Format, hugeFile: Problem) async throws {
        // Диск на 40 МБ.
        try await TestDisk.use(format) { disk in
            let folder = try SaveFolder(url: disk.makeFolder())

            try folder.checkRoom(for: [30_000_000])
            #expect(throws: Problem.diskFull) { try folder.checkRoom(for: [30_000_000, 30_000_000]) }
            #expect(throws: hugeFile) { try folder.checkRoom(for: [5_000_000_000]) }
        }
    }

    @Test("Если о диске ничего не известно, это не повод отказать")
    func unknownDisk() throws {
        try SaveFolder(url: URL(filePath: "/Volumes/нет такой флешки")).checkRoom(for: [1 << 50])
    }
}
