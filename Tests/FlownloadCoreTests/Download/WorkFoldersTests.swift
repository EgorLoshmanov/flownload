@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Временные папки загрузок.
@Suite(.timeLimit(.minutes(1)))
struct WorkFoldersTests {
    let temporary = try! TemporaryFolder()
    /// Каждый раз новый объект с теми же настройками: так их видит приложение после перезапуска.
    var folders: WorkFolders {
        WorkFolders(defaults: UserDefaults(suiteName: temporary.url.appending(path: "settings").path)!)
    }

    @Test("Папка есть, пока идёт работа, а потом исчезает вместе со всем, что в ней", arguments: [false, true])
    func livesDuringTheWork(fails: Bool) async throws {
        struct Trouble: Error {}
        let places = Collected<URL>()

        let result = await Result {
            try await folders.use(near: temporary.url) { place in
                places.append(place)
                try Data("часть".utf8).write(to: place.appending(path: "часть.mp4"))
                #expect(folders.unfinished == [place.path])
                if fails { throw Trouble() }
                return 5
            }
        }

        #expect((try? result.get()) == (fails ? nil : 5))
        #expect(try !exists(#require(places.all.first)))
        #expect(folders.unfinished == [])
    }

    @Test("В папку человека временные файлы не попадают, а чужие программы их не видят")
    func isHiddenFromOthers() async throws {
        let person = temporary.url.appending(path: "Видео")
        try FileManager.default.createDirectory(at: person, withIntermediateDirectories: false)
        try await folders.use(near: person) { place in
            #expect(try FileManager.default.contentsOfDirectory(atPath: person.path) == [])
            let rights = try FileManager.default.attributesOfItem(atPath: place.path)[.posixPermissions] as? Int
            #expect(rights == 0o700)
        }
    }

    @Test("После сбоя папка остаётся, и следующий запуск приложения её убирает")
    func removesAbandoned() throws {
        let abandoned = try (0..<2).map { _ in try folders.create(near: temporary.url) }
        for place in abandoned { try Data("часть".utf8).write(to: place.appending(path: "часть.mp4")) }
        #expect(folders.unfinished == abandoned.map(\.path))

        folders.removeAbandoned()

        #expect(!abandoned.contains(where: exists))
        #expect(folders.unfinished == [])
    }

    @Test("Загрузку во второй открытой копии приложения запуск не трогает")
    func keepsFoldersInUse() async throws {
        try await folders.use(near: temporary.url) { place in
            folders.removeAbandoned()

            #expect(exists(place))
            #expect(folders.unfinished == [place.path])
        }
        #expect(folders.unfinished == [])
    }

    @Test("Если диск с папкой не подключён, она дождётся следующего раза")
    func waitsForTheDisk() throws {
        let place = try folders.create(near: temporary.url)
        let away = temporary.url.appending(path: "диск не подключён")
        try FileManager.default.moveItem(at: place, to: away)

        folders.removeAbandoned()
        #expect(folders.unfinished == [place.path])

        try FileManager.default.moveItem(at: away, to: place)
        folders.removeAbandoned()
        #expect(!exists(place))
        #expect(folders.unfinished == [])
    }

    @Test("Если на диске нет места даже для папки, это понятная ошибка")
    func fullDisk() async throws {
        try await TestDisk.use(.macOS) { disk in
            let person = try disk.makeFolder()
            // Пишем, пока место не кончится.
            let filler = person.appending(path: "занято")
            FileManager.default.createFile(atPath: filler.path, contents: nil)
            let file = try FileHandle(forWritingTo: filler)
            for size in [1 << 20, 1 << 12] { while (try? file.write(contentsOf: Data(count: size))) != nil {} }
            try file.close()

            await #expect(throws: Problem.diskFull) { try await folders.use(near: person) { _ in } }
            #expect(folders.unfinished == [])
        }
    }

    private func exists(_ place: URL) -> Bool {
        FileManager.default.fileExists(atPath: place.path)
    }
}

private extension Result where Failure == any Error {
    init(_ work: () async throws -> Success) async {
        do { self = .success(try await work()) } catch { self = .failure(error) }
    }
}
