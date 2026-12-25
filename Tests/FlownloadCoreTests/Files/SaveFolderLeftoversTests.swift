@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Временные файлы в папке человека, которые остались, если компьютер выключился посреди сохранения.
struct SaveFolderLeftoversTests {
    let temporary = try! TemporaryFolder()
    var folder: SaveFolder { SaveFolder(url: temporary.url) }

    @Test("Старые временные файлы удаляются, а всё остальное остаётся")
    func removesOnlyItsOwn() throws {
        let day = -24 * 3600.0
        try make(".flownload-старый", age: day)
        try make(".flownload-свежий", age: -60)
        try make("flownload-человека", age: day)
        try make(".скрытый", age: day)
        try make("Видео.mp4", age: day)
        // Папок с таким именем приложение не создаёт, значит, она чужая.
        try FileManager.default.createDirectory(at: temporary.url.appending(path: ".flownload-папка"), withIntermediateDirectories: false)
        try setAge(day, of: ".flownload-папка")

        folder.removeLeftovers()

        #expect(try temporary.contents() == [".flownload-папка", ".flownload-свежий", ".скрытый", "flownload-человека", "Видео.mp4"].sorted())
    }

    @Test("Если папки нет, ничего не происходит")
    func missingFolder() {
        SaveFolder(url: temporary.url.appending(path: "нет")).removeLeftovers()
    }

    private func make(_ name: String, age: TimeInterval) throws {
        try Data("что-то".utf8).write(to: temporary.url.appending(path: name))
        try setAge(age, of: name)
    }

    private func setAge(_ age: TimeInterval, of name: String) throws {
        let date = Date(timeIntervalSinceNow: age)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: temporary.url.appending(path: name).path)
    }
}
