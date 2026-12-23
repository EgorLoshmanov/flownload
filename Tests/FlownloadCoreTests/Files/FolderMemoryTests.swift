import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признак 5.1: без настройки файлы попадают в «Загрузки», а выбранная папка запоминается и после перезапуска.
struct FolderMemoryTests {
    /// Настройки тестов лежат здесь, а не среди настроек настоящих программ, и исчезают вместе с папкой.
    let storage = try! TemporaryFolder()
    let downloads = URL(filePath: "/Users/someone/Downloads", directoryHint: .isDirectory)

    /// Каждый раз новый объект с тем же хранилищем: так приложение видит настройки после перезапуска.
    private var memory: FolderMemory {
        FolderMemory(defaults: UserDefaults(suiteName: storage.url.appending(path: "settings").path)!, downloads: downloads)
    }

    @Test func isDownloadsUntilSomethingIsChosen() {
        #expect(memory.folder == downloads)
        #expect(FolderMemory(defaults: UserDefaults(suiteName: storage.url.appending(path: "settings").path)!).folder == .downloadsDirectory)
    }

    @Test("Выбор сохраняется после перезапуска", arguments: [
        URL(filePath: "/Users/someone/Movies", directoryHint: .isDirectory),
        URL(filePath: "/Users/someone/Movies", directoryHint: .notDirectory),
        URL(filePath: "/Volumes/Флешка №1/Видео 100% #новое? 😀 a%20b", directoryHint: .isDirectory),
        FileManager.default.temporaryDirectory,
    ])
    func remembersTheChoice(chosen: URL) {
        memory.remember(chosen)
        #expect(memory.folder == chosen)
        #expect(memory.folder.path == chosen.path)
    }

    @Test func theLastChoiceWins() {
        memory.remember(URL(filePath: "/Volumes/Первая"))
        memory.remember(URL(filePath: "/Volumes/Вторая"))
        #expect(memory.folder == URL(filePath: "/Volumes/Вторая"))
    }

    @Test("Если выбранная папка исчезла, приложение сообщает об этом, а не сохраняет молча в «Загрузки»")
    func missingFolderIsNotReplacedWithDownloads() throws {
        let chosen = storage.url.appending(path: "Удалённая папка", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        memory.remember(chosen)

        try FileManager.default.removeItem(at: chosen)

        #expect(memory.folder == chosen)
        #expect(throws: Problem.folderUnavailable) { try SaveFolder(url: memory.folder).check() }
    }
}
