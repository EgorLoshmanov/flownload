import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признаки 5.2, 5.3 и 7.4 на настоящих дисках других форматов: флешках (ExFAT и FAT32) и внешнем диске Mac (HFS+).
/// Скачанный файл лежит на диске компьютера, поэтому каждый раз переезжает с одного диска на другой.
///
/// macOS подключает диск больше секунды, а на занятом компьютере — больше десяти. Поэтому на каждый формат он один,
/// и проверки идут на нём по очереди.
@Suite(.timeLimit(.minutes(5)))
struct OtherDiskTests {
    let temporary = try! TemporaryFolder()

    @Test("На флешки и внешние диски файлы сохраняются так же надёжно", arguments: TestDisk.Format.allCases)
    func savesToAnotherDisk(format: TestDisk.Format) async throws {
        let disconnected = try await TestDisk.use(format) { disk in
            try fileArrivesWhole(at: disk.makeFolder(), canAppearEmpty: format != .macOS)
            try simultaneousSavesKeepEveryFile(in: disk.makeFolder())
            try expectAnyTitleIsAccepted(in: disk.makeFolder(), from: temporary)
            try await cancellationLeavesNothing(in: disk.makeFolder())
            try hugeFileIsRefused(by: disk.makeFolder(), with: format == .fat32 ? .folderUnavailable : .diskFull)
            try fullDiskIsReported(for: disk.makeFolder())
            return try disk.makeFolder()
        }
        try disconnectedDiskIsReported(for: disconnected)
    }

    /// Файл доезжает целым, под нужным именем не виден недописанным, а готовые файлы не меняются.
    ///
    /// Флешка не умеет переносить без замены. Имя на ней сначала занимает пустой файл, но лишь на миг и когда копия уже готова.
    private func fileArrivesWhole(at url: URL, canAppearEmpty: Bool) throws {
        let folder = SaveFolder(url: url)
        try folder.check()
        #expect(try url.names() == [])

        var video = Data(count: 10_000_003)
        video.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, $0.count) }
        let file = temporary.url.appending(path: "скачанное")
        try video.write(to: file)
        let sizes = try sizesSeen(at: url.path + "/Название (1080p).mp4") {
            let saved = try folder.save(file, as: "Название (1080p).mp4")
            #expect(saved.lastPathComponent == "Название (1080p).mp4")
        }
        #expect(sizes.subtracting(canAppearEmpty ? [0] : []) == [video.count])
        #expect(try temporary.contents() == [])

        let second = try folder.save(temporary.makeFile("второй"), as: "Название (1080p).mp4")
        #expect(second.lastPathComponent == "Название (1080p) 2.mp4")
        #expect(try String(contentsOf: second, encoding: .utf8) == "второй")
        #expect(try Data(contentsOf: url.appending(path: "Название (1080p).mp4")) == video)
        #expect(try url.names() == ["Название (1080p) 2.mp4", "Название (1080p).mp4"])
    }

    private func simultaneousSavesKeepEveryFile(in url: URL) throws {
        let expected = try (1...5).map { try saveTogether("Название \($0).mp4", to: SaveFolder(url: url), from: temporary) }
        #expect(expected.allSatisfy { $0.count == 12 })
        #expect(try url.files() == expected.reduce(into: [:]) { $0.merge($1) { "\($0) и \($1)" } })
    }

    /// Отмена посреди копирования. До неё в папке лежит только временная копия, после неё — ничего, а скачанный файл цел.
    private func cancellationLeavesNothing(in url: URL) async throws {
        // Вместо файла даём канал: пока он открыт, копирование не закончится.
        let file = temporary.url.appending(path: "скачанное")
        try #require(mkfifo(file.path, 0o600) == 0)
        let channel = try FileHandle(forUpdating: file)
        try channel.write(contentsOf: Data("начало видео".utf8))
        let saving = Task.detached { try SaveFolder(url: url).save(file, as: "Название.mp4") }

        let halfway = try await inBackground {
            let deadline = Date(timeIntervalSinceNow: 10)
            while try url.names().isEmpty, Date.now < deadline { usleep(1000) }
            let names = try url.names()
            saving.cancel()
            try channel.close()
            return names
        }

        // По этому началу имени приложение узнаёт свои временные файлы.
        #expect(halfway.map { $0.prefix(11) } == [".flownload-"])
        await #expect(throws: Problem.self) { try await saving.value }
        #expect(try url.names() == [])
        #expect(try temporary.contents() == ["скачанное"])
        try FileManager.default.removeItem(at: file)
    }

    /// Файл в 4 ГБ не помещается на маленький диск, а на FAT32 такой не поместится никогда. Узнаём об этом сразу, до копирования:
    /// иначе и FAT32 сначала заполнился бы целиком и сообщил, что кончилось место.
    private func hugeFileIsRefused(by url: URL, with problem: Problem) throws {
        // Файл пустой внутри и на диске компьютера места не занимает.
        let file = try temporary.makeFile("", named: "огромный")
        try FileHandle(forWritingTo: file).truncate(atOffset: 1 << 32)

        #expect(throws: problem) { try SaveFolder(url: url).save(file, as: "Название.mp4") }

        #expect(try url.names() == [])
        #expect(try temporary.contents() == ["огромный"])
        try FileManager.default.removeItem(at: file)
    }

    /// Кончилось место: сообщаем об этом, скачанный файл остаётся на месте, на диске нет ничего лишнего.
    private func fullDiskIsReported(for url: URL) throws {
        let folder = SaveFolder(url: url)
        let file = temporary.url.appending(path: "скачанное")
        try Data(count: 3_000_000).write(to: file)
        let filler = url.appending(path: "заполнитель")
        try fillTheDisk(with: filler)

        #expect(throws: Problem.diskFull) { try folder.check() }
        #expect(throws: Problem.diskFull) { try folder.save(file, as: "Название.mp4") }
        #expect(try url.names() == ["заполнитель"])
        #expect(try temporary.contents() == ["скачанное"])

        try FileManager.default.removeItem(at: filler)
        try folder.check()
        _ = try folder.save(file, as: "Название.mp4")
        #expect(try url.names() == ["Название.mp4"])
    }

    private func disconnectedDiskIsReported(for url: URL) throws {
        let folder = SaveFolder(url: url)
        let file = try temporary.makeFile("новый", named: "скачанное")
        #expect(throws: Problem.folderUnavailable) { try folder.check() }
        #expect(throws: Problem.folderUnavailable) { try folder.save(file, as: "Название.mp4") }
        #expect(try temporary.files() == ["скачанное": "новый"])
    }

    /// Размеры, с которыми файл попадался на глаза, пока шла работа и сразу после неё.
    private func sizesSeen(at path: String, during work: () throws -> Void) throws -> Set<Int> {
        let sizes = Collected<Int>()
        let finished = Collected<Bool>()
        let stopped = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            var info = stat()
            var isLast = false
            while !isLast {
                isLast = !finished.all.isEmpty
                if stat(path, &info) == 0 { sizes.append(Int(info.st_size)) }
            }
            stopped.signal()
        }
        let result = Result { try work() }
        finished.append(true)
        stopped.wait()
        try result.get()
        return Set(sizes.all)
    }

    private func fillTheDisk(with file: URL) throws {
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        for size in [1 << 20, 1 << 16, 1 << 12, 1 << 9, 1] {
            while (try? handle.write(contentsOf: Data(count: size))) != nil {}
        }
        try? handle.close()
    }
}
