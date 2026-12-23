import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признаки 5.1, 5.2, 5.3 и 7.4: файл попадает в выбранную папку, готовые файлы не меняются, о беде с папкой узнаём сразу.
@Suite(.timeLimit(.minutes(1)))
struct SaveFolderTests {
    /// Здесь лежит скачанный файл, пока его не сохранили.
    let temporary = try! TemporaryFolder()
    /// Сюда его сохраняют.
    let chosen = try! TemporaryFolder()
    var folder: SaveFolder { SaveFolder(url: chosen.url) }

    @Test func movesTheFileToTheFolder() throws {
        let file = try temporary.makeFile("новый")

        let saved = try folder.save(file, as: "Название (1080p).mp4")

        #expect(saved == chosen.url.appending(path: "Название (1080p).mp4"))
        #expect(try chosen.files() == ["Название (1080p).mp4": "новый"])
        #expect(try temporary.contents() == [])
    }

    @Test("Если имя занято, новый файл получает номер, а прежние не меняются")
    func busyNameGetsANumber() throws {
        _ = try chosen.makeFile("старый", named: "Название (1080p).mp4")

        let second = try folder.save(temporary.makeFile("второй"), as: "Название (1080p).mp4")
        let third = try folder.save(temporary.makeFile("третий"), as: "Название (1080p).mp4")

        #expect(second.lastPathComponent == "Название (1080p) 2.mp4")
        #expect(third.lastPathComponent == "Название (1080p) 3.mp4")
        #expect(try chosen.files() == [
            "Название (1080p).mp4": "старый", "Название (1080p) 2.mp4": "второй", "Название (1080p) 3.mp4": "третий",
        ])
    }

    @Test("Имена, которые отличаются только регистром или записью «й» и «ё», на диске Mac совпадают")
    func sameNameInOtherSpellingIsBusy() throws {
        _ = try chosen.makeFile("старый", named: "ЁЛКА И Йод.mp4".precomposedStringWithCanonicalMapping)

        let saved = try folder.save(temporary.makeFile("новый"), as: "ёлка и йод.mp4".decomposedStringWithCanonicalMapping)

        #expect(saved.lastPathComponent == "ёлка и йод 2.mp4")
        #expect(try chosen.files() == ["ЁЛКА И Йод.mp4": "старый", "ёлка и йод 2.mp4": "новый"])
    }

    @Test("Имя, занятое папкой или ссылкой в никуда, тоже занято")
    func foldersAndLinksKeepTheirNames() throws {
        try FileManager.default.createDirectory(at: chosen.url.appending(path: "Папка.mp4"), withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(atPath: chosen.url.appending(path: "Ссылка.mp4").path, withDestinationPath: "нет такого")

        #expect(try folder.save(temporary.makeFile("1"), as: "Папка.mp4").lastPathComponent == "Папка 2.mp4")
        #expect(try folder.save(temporary.makeFile("2"), as: "Ссылка.mp4").lastPathComponent == "Ссылка 2.mp4")
        #expect(try chosen.contents() == ["Папка 2.mp4", "Папка.mp4", "Ссылка 2.mp4", "Ссылка.mp4"])
    }

    @Test("Файлы не теряются, когда их сохраняют сразу несколько, а другая программа создаёт свои с такими же именами")
    func simultaneousSavesKeepEveryFile() throws {
        for round in 1...30 {
            let expected = try saveTogether("Название \(round).mp4", to: folder, from: temporary)
            #expect(expected.count == 12)
            #expect(try chosen.files().filter { $0.key.hasPrefix("Название \(round)") } == expected)
            for name in expected.keys { try FileManager.default.removeItem(at: chosen.url.appending(path: name)) }
        }
        #expect(try temporary.contents() == [])
    }

    @Test("Любое название подходит диску")
    func anyTitleIsAccepted() throws {
        try expectAnyTitleIsAccepted(in: chosen.url, from: temporary)
    }

    @Test("Номера идут до 999, дальше приложение сообщает об ошибке")
    func numbersGoUpTo999() throws {
        let name = FileName.make(title: String(repeating: "й", count: 1000), videoID: "id", quality: "1080p", fileExtension: "mp4")
        _ = try chosen.makeFile("", named: name)
        for number in 2...998 { _ = try chosen.makeFile("", named: name.replacing(".mp4", with: " \(number).mp4")) }

        let last = try folder.save(temporary.makeFile("последний"), as: name)

        #expect(last.lastPathComponent == name.replacing(".mp4", with: " 999.mp4"))
        #expect(try String(contentsOf: last, encoding: .utf8) == "последний")
        #expect(throws: Problem.self) { try folder.save(temporary.makeFile("лишний"), as: name) }
        #expect(try chosen.contents().count == 999)
    }

    @Test("Имя попадает на диск в точности таким, каким его передали: разложенные «й» и «ё» портятся на других компьютерах")
    func keepsTheSpellingOfTheName() throws {
        let name = "Ёлка и йод.mp4".precomposedStringWithCanonicalMapping

        _ = try folder.save(temporary.makeFile("новый"), as: name)

        #expect(try chosen.contents().map { Array($0.utf8) } == [Array(name.utf8)])
    }

    @Test("Если диск не знает знака, например совсем нового эмодзи, вместо него ставится подчёркивание")
    func characterUnknownToTheDiskIsReplaced() throws {
        // U+0378 не занят ни одним знаком, и диск Mac отказывается от имени с ним.
        let saved = try folder.save(temporary.makeFile("новый"), as: "Обзор \u{378} 🤯 (1080p).mp4")

        #expect(saved.lastPathComponent == "Обзор _ 🤯 (1080p).mp4")
        #expect(try chosen.files() == ["Обзор _ 🤯 (1080p).mp4": "новый"])
    }

    @Test("Проверка папки пишет по-настоящему, но ничего после себя не оставляет")
    func checkWritesAndCleansUp() throws {
        _ = try chosen.makeFile("старый", named: "Название.mp4")
        let longAgo = Date(timeIntervalSince1970: 0)
        try FileManager.default.setAttributes([.modificationDate: longAgo], ofItemAtPath: chosen.url.path)

        try folder.check()

        // Дата папки меняется, когда в ней создают и удаляют файлы.
        #expect(try FileManager.default.attributesOfItem(atPath: chosen.url.path)[.modificationDate] as? Date != longAgo)
        #expect(try chosen.files() == ["Название.mp4": "старый"])
    }

    @Test("Пробный файл проверки можно узнать по имени, если компьютер выключится и файл останется в папке")
    func trialFileIsRecognizable() throws {
        let seen = Collected<String>()
        let watcher = Thread { [url = chosen.url] in
            while !Thread.current.isCancelled { try? url.names().forEach(seen.append) }
        }
        watcher.start()
        defer { watcher.cancel() }

        for _ in 1...10_000 where seen.all.isEmpty { try folder.check() }

        #expect(Set(seen.all.map { $0.prefix(11) }) == [".flownload-"])
    }

    @Test("Папки нет: сообщаем об этом, а скачанный файл остаётся на месте")
    func missingFolderIsReported() throws {
        try expectUnavailable(SaveFolder(url: chosen.url.appending(path: "нет такой")))
        #expect(try chosen.contents() == [])
    }

    @Test func fileInsteadOfFolderIsReported() throws {
        let file = try chosen.makeFile("старый", named: "Название.mp4")
        try expectUnavailable(SaveFolder(url: file))
        #expect(try chosen.files() == ["Название.mp4": "старый"])
    }

    @Test func folderWithoutPermissionIsReported() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: chosen.url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: chosen.url.path) }

        try expectUnavailable(folder)
        #expect(try chosen.contents() == [])
    }

    @Test("Пропал сам скачанный файл: папка ни при чём")
    func missingFileIsNotBlamedOnTheFolder() throws {
        let error = #expect(throws: Problem.self) {
            try folder.save(temporary.url.appending(path: "нет такого"), as: "Название.mp4")
        }
        #expect(try chosen.contents() == [])
        guard case .unexpected = error else {
            Issue.record("Вместо «пропал файл» получили \(String(describing: error))")
            return
        }
    }

    private func expectUnavailable(_ folder: SaveFolder) throws {
        let file = try temporary.makeFile("новый", named: "скачанное")
        #expect(throws: Problem.folderUnavailable) { try folder.check() }
        #expect(throws: Problem.folderUnavailable) { try folder.save(file, as: "Название.mp4") }
        #expect(try temporary.files() == ["скачанное": "новый"])
    }
}

/// Сохраняет файлы с неудобными и очень длинными названиями. Имя должно подойти, даже если к нему добавится самый длинный номер.
func expectAnyTitleIsAccepted(in url: URL, from temporary: TemporaryFolder) throws {
    let titles = [
        "AC/DC: Live 12:30", "Кто \"он\"? <1|2> *\\*", ".скрытый", "Первая\nвторая", "Ёлка и йод", "Семья 👨‍👩‍👧‍👦 🏴󠁧󠁢󠁥󠁮󠁧󠁿", "한국어 漢字 العربية",
    ] + ["й", "ǖ", "漢", "각", "😀", "👨‍👩‍👧‍👦"].map { String(repeating: $0, count: 1000) }
    let names = titles.flatMap {
        let name = FileName.make(title: $0, videoID: "SkVqJ1SGeL0", quality: "1080p", fileExtension: "mp4")
        return [name, name.replacing(".mp4", with: " 999.mp4")]
    }
    for name in names {
        #expect(try SaveFolder(url: url).save(temporary.makeFile(name), as: name).lastPathComponent == name)
    }
    #expect(try url.files() == Dictionary(uniqueKeysWithValues: names.map { ($0, $0) }))
}

/// Одновременно сохраняет восемь файлов под одним именем, пока «другая программа» создаёт четыре своих с такими же именами.
/// Возвращает, что после этого должно лежать в папке: имена и содержимое файлов.
func saveTogether(_ name: String, to folder: SaveFolder, from temporary: TemporaryFolder) throws -> [String: String] {
    let files = try (1...8).map { try temporary.makeFile("загрузка \($0)") }
    let results = Collected<Result<(name: String, text: String), any Error>>()
    DispatchQueue.concurrentPerform(iterations: 12) { index in
        results.append(Result {
            if index < files.count {
                return (try folder.save(files[index], as: name).lastPathComponent, "загрузка \(index + 1)")
            }
            return (try makeFileLikeAnotherProgram(name, "чужой \(index)", in: folder.url), "чужой \(index)")
        })
    }
    return Dictionary(try results.all.map { try $0.get() }.map { ($0.name, $0.text) }) { "\($0) и \($1)" }
}

/// Создаёт файл под первым свободным именем в обход приложения.
private func makeFileLikeAnotherProgram(_ name: String, _ text: String, in folder: URL) throws -> String {
    for number in 1... {
        let candidate = number == 1 ? name : name.replacing(".mp4", with: " \(number).mp4")
        let descriptor = open(folder.path + "/" + candidate, O_CREAT | O_EXCL | O_WRONLY, 0o644)
        if descriptor >= 0 {
            try FileHandle(fileDescriptor: descriptor, closeOnDealloc: true).write(contentsOf: Data(text.utf8))
            return candidate
        }
        guard errno == EEXIST else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    }
    fatalError("Имена кончились")
}

extension TemporaryFolder {
    func makeFile(_ text: String, named name: String = UUID().uuidString) throws -> URL {
        let file = url.appending(path: name)
        try Data(text.utf8).write(to: file)
        return file
    }

    /// Имена файлов и их содержимое.
    func files() throws -> [String: String] {
        try url.files()
    }
}

extension URL {
    /// Что лежит в этой папке. На флешках macOS сама кладёт рядом с файлом спутник «._имя» с его свойствами, такие не считаем.
    func names() throws -> [String] {
        let all = try FileManager.default.contentsOfDirectory(atPath: path)
        return all.filter { !($0.hasPrefix("._") && all.contains(String($0.dropFirst(2)))) }.sorted()
    }

    /// Имена файлов в этой папке и их содержимое.
    func files() throws -> [String: String] {
        try Dictionary(uniqueKeysWithValues: names().map { ($0, try String(contentsOf: appending(path: $0), encoding: .utf8)) })
    }
}
