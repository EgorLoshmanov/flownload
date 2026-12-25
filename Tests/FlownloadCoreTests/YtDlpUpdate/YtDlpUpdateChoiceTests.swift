import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Какая из версий yt-dlp работает и что убирается при запуске приложения. Интернет здесь не нужен.
@Suite(.timeLimit(.minutes(1)))
struct YtDlpUpdateChoiceTests {
    let folder = try! TemporaryFolder()
    var library: YtDlpLibrary { YtDlpLibrary(bundled: folder.bundled, updates: folder.updates) }

    @Test("Работает самая новая версия, встроенная или скачанная", arguments: [
        ("2026.11.10", [], "2026.11.10"),
        ("2026.11.10", ["2026.12.12"], "2026.12.12"),
        // Сравниваются номера, а не буквы.
        ("2026.9.30", ["2026.10.1", "2026.12.12", "2026.12.2"], "2026.12.12"),
        ("2026.11.10", ["2026.11.10.1"], "2026.11.10.1"),
        // После обновления самого приложения встроенная версия бывает новее скачанной.
        ("2027.01.15", ["2026.11.10", "2026.12.12"], "2027.01.15"),
    ])
    func choosesTheNewest(bundled: String, downloaded: [String], expected: String) async throws {
        try folder.bundle(bundled)
        for version in downloaded { try folder.install(version) }

        #expect(library.program() == expectedProgram(expected, bundled: bundled))
        #expect(try await version(of: library.program()) == expected)
    }

    @Test("Из двух одинаковых версий берётся встроенная: скачанную тогда можно убрать")
    func prefersTheBundledCopy() throws {
        try folder.bundle("2026.12.12")
        try folder.install("2026.12.12")

        #expect(library.program() == expectedProgram("2026.12.12", bundled: "2026.12.12"))
    }

    @Test("Новая версия видна сразу, как только появилась")
    func noticesChanges() throws {
        try folder.bundle("2026.11.10")
        let library = library
        #expect(library.program() == expectedProgram("2026.11.10", bundled: "2026.11.10"))

        try folder.install("2026.12.12")
        #expect(library.program() == expectedProgram("2026.12.12", bundled: "2026.11.10"))

        try FileManager.default.removeItem(at: folder.updates)
        #expect(library.program() == expectedProgram("2026.11.10", bundled: "2026.11.10"))
    }

    enum Damage: CaseIterable {
        case noProgram, noPermission, folderInsteadOfProgram, emptyFolder, fileInsteadOfFolder
    }

    @Test("Если скачанная версия испорчена, работает следующая исправная", arguments: Damage.allCases)
    func skipsABrokenCopy(damage: Damage) throws {
        try folder.bundle("2026.10.01")
        try folder.install("2026.11.10")
        try folder.install("2026.12.12")
        try spoil(folder.updates.appending(path: "2026.12.12"), damage)

        #expect(library.program() == expectedProgram("2026.11.10", bundled: "2026.10.01"))

        try spoil(folder.updates.appending(path: "2026.11.10"), damage)
        #expect(library.program() == expectedProgram("2026.10.01", bundled: "2026.10.01"))
    }

    @Test("Если испорчена встроенная версия, работает скачанная, даже более старая")
    func skipsABrokenBundledCopy() throws {
        try folder.bundle("2026.12.12")
        try folder.install("2026.11.10")
        try spoil(folder.bundled, .noProgram)

        #expect(library.program() == expectedProgram("2026.11.10", bundled: "2026.12.12"))
    }

    @Test("Когда исправных нет, называет встроенную: ошибка запуска скажет, чего не хватает")
    func fallsBackToTheBundledCopy() {
        #expect(library.program() == expectedProgram("", bundled: ""))
    }

    @Test("Встроенная версия с непонятным номером считается самой старой", arguments: [nil, "", "свежая", "2026.12.12-beta"])
    func unknownVersionIsTheOldest(text: String?) throws {
        try folder.bundle("2026.12.12")
        let file = folder.bundled.appending(path: "version.txt")
        try FileManager.default.removeItem(at: file)
        if let text { try Data(text.utf8).write(to: file) }
        #expect(library.program() == expectedProgram("2026.12.12", bundled: "2026.12.12"))

        try folder.install("2023.01.01")
        #expect(library.program() == expectedProgram("2023.01.01", bundled: "2026.12.12"))
    }

    @Test("Недокачанное и чужие папки версиями не считаются")
    func ignoresEverythingElse() throws {
        try folder.bundle("2026.11.10")
        for name in [".unfinished-1", ".unfinished-1/2026.12.12", "nightly", "2026.12.12-beta", "2026.12.12 copy"] {
            try folder.install(name)
        }

        #expect(library.program() == expectedProgram("2026.11.10", bundled: "2026.11.10"))
    }

    // MARK: Уборка при запуске

    @Test("Остаётся только самая новая версия, прежние и недокачанное исчезают")
    func keepsOnlyTheNewest() async throws {
        try folder.bundle("2026.10.01")
        for name in ["2026.9.30", "2026.11.10", "2026.12.12", ".unfinished-1"] { try folder.install(name) }

        library.removeLeftovers()

        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
        #expect(try await version(of: library.program()) == "2026.12.12")
        #expect(folder.names(in: folder.bundled) == ["_internal", "version.txt", "yt-dlp_macos"])
    }

    @Test("Если новее всех встроенная версия, скачанные больше не нужны", arguments: ["2026.12.12", "2027.01.15"])
    func removesCopiesOlderThanTheBundledOne(bundled: String) throws {
        try folder.bundle(bundled)
        for version in ["2026.11.10", "2026.12.12"] { try folder.install(version) }

        library.removeLeftovers()

        #expect(folder.names(in: folder.updates) == [])
        #expect(library.program() == expectedProgram(bundled, bundled: bundled))
    }

    @Test("Испорченная версия исчезает, а работающая остаётся")
    func removesBrokenCopies() throws {
        try folder.bundle("2026.10.01")
        for version in ["2026.11.10", "2026.12.12"] { try folder.install(version) }
        try spoil(folder.updates.appending(path: "2026.12.12"), .noPermission)

        library.removeLeftovers()

        #expect(folder.names(in: folder.updates) == ["2026.11.10"])
    }

    @Test("Версия, которой сейчас пользуется вторая открытая копия приложения, остаётся до следующего запуска")
    func keepsTheRunningVersion() async throws {
        try folder.bundle("2027.01.15")
        try folder.install("2026.11.10")
        let download = try await folder.startDownload(with: "2026.12.12", at: folder.updates.appending(path: "2026.12.12"))

        library.removeLeftovers()

        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
        try folder.finishDownload()
        #expect(try await download.value == .init(exitCode: 0, output: "2026.12.12\n", errors: ""))
        library.removeLeftovers()
        #expect(folder.names(in: folder.updates) == [])
    }

    @Test("Чужие файлы и папки остаются на месте")
    func keepsForeignFiles() throws {
        try folder.bundle("2026.12.12")
        try folder.install("2026.11.10")
        try folder.install("Мои видео")
        try Data("важное".utf8).write(to: folder.updates.appending(path: "заметки.txt"))

        library.removeLeftovers()

        #expect(folder.names(in: folder.updates).sorted() == ["Мои видео", "заметки.txt"].sorted())
    }

    @Test("Если обновлений ещё не было, уборка ничего не делает")
    func cleaningNothingIsFine() throws {
        try folder.bundle("2026.12.12")

        library.removeLeftovers()

        #expect(try folder.contents() == ["bundled"])
    }

    private func expectedProgram(_ version: String, bundled: String) -> URL {
        let place = version == bundled ? folder.bundled : folder.updates.appending(path: version)
        return place.appending(path: "yt-dlp_macos")
    }

    private func spoil(_ copy: URL, _ damage: Damage) throws {
        let files = FileManager.default
        let program = copy.appending(path: "yt-dlp_macos")
        switch damage {
        case .noProgram:
            try files.removeItem(at: program)
        case .noPermission:
            try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: program.path)
        case .folderInsteadOfProgram:
            try files.removeItem(at: program)
            try files.createDirectory(at: program, withIntermediateDirectories: false)
        case .emptyFolder:
            try files.removeItem(at: copy)
            try files.createDirectory(at: copy, withIntermediateDirectories: false)
        case .fileInsteadOfFolder:
            try files.removeItem(at: copy)
            try Data("#!/bin/bash".utf8).write(to: copy)
        }
    }
}
