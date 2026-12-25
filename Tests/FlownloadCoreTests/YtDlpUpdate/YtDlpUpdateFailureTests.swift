@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признаки 8.2 и 8.3: что бы ни случилось, работает прежняя версия, а лишних файлов не остаётся.
@Suite(.timeLimit(.minutes(1)))
struct YtDlpUpdateFailureTests {
    let folder = try! TemporaryFolder()

    // MARK: Подмена и порча

    enum Forgery: CaseIterable {
        case changedSums, damagedSignature, foreignKey, signatureOfAnotherRelease, emptySignature
    }

    @Test("8.2. Если подпись не подходит, архив даже не скачивается", arguments: Forgery.allCases)
    func refusesAForgedSignature(forgery: Forgery) async throws {
        var release = try await FakeRelease("2026.12.12", in: folder)
        switch forgery {
        case .changedSums:
            // Подменить архив и исправить сумму мало: подпись останется от прежней.
            release.archive = try await FakeRelease("2026.12.12", script: "echo чужая программа", in: folder).archive
            release.sums = FakeRelease.sums(of: release.archive)
        case .damagedSignature: release.signature[release.signature.count - 1] ^= 1
        case .foreignKey: release.signature = TestKey.foreign.sign(release.sums)
        case .signatureOfAnotherRelease: release.signature = try await FakeRelease("2026.11.30", in: folder).signature
        case .emptySignature: release.signature = Data()
        }
        let server = try await ReleaseServer(release)

        let reason = try await folder.expectFailure(from: server)

        #expect(reason.contains("signature"))
        #expect(server.files.all == Array(release.files.prefix(2)))
    }

    enum Damage: CaseIterable {
        case oneBit, cut, empty, anotherArchive
    }

    @Test("8.2. Испорченный или подменённый архив отклоняется, и программа из него не запускается", arguments: Damage.allCases)
    func refusesADamagedArchive(damage: Damage) async throws {
        let leavesTrace = "touch '\(folder.url.path)/запущена'; echo 2026.12.12"
        var release = try await FakeRelease("2026.12.12", script: leavesTrace, in: folder)
        switch damage {
        case .oneBit: release.archive[release.archive.count / 2] ^= 1
        case .cut: release.archive.removeLast()
        case .empty: release.archive = Data()
        case .anotherArchive: release.archive = try await FakeRelease("2026.12.12", script: leavesTrace + " ", in: folder).archive
        }

        let reason = try await folder.expectFailure(from: ReleaseServer(release))

        #expect(reason.contains("checksum"))
        #expect(!folder.has("запущена"))
    }

    @Test("8.2. Старый выпуск с настоящей подписью под видом нового не ставится")
    func refusesAnOldReleaseUnderANewNumber() async throws {
        let old = try await FakeRelease("2026.11.30", in: folder)
        // Файлы и подпись подлинные, но лежат по адресу нового выпуска.
        let server = try await ReleaseServer { old.answer($0.replacing("2026.12.12", with: "2026.11.30")) }

        let reason = try await folder.expectFailure(from: server)

        #expect(reason.contains("2026.11.30"))
    }

    @Test("Если в подписанном списке нет нужного архива, обновления нет")
    func refusesSumsWithoutTheArchive() async throws {
        var release = try await FakeRelease("2026.12.12", in: folder)
        let lines = String(decoding: release.sums, as: UTF8.self).split(separator: "\n").filter { !$0.hasSuffix(" yt-dlp_macos.zip") }
        release.sums = Data(lines.joined(separator: "\n").utf8)
        release.signature = TestKey.trusted.sign(release.sums)
        let server = try await ReleaseServer(release)

        let reason = try await folder.expectFailure(from: server)

        #expect(reason.contains("yt-dlp_macos.zip"))
        #expect(server.files.all.count == 2)
    }

    @Test("Подлинный выпуск, который здесь не работает, не ставится", arguments: [
        "exit 1", "echo 2026.12.12; exit 1", "echo Привет", "true", "kill -9 $$", "echo 2026.12.12; echo 2026.12.12",
    ])
    func refusesAProgramThatDoesNotWork(script: String) async throws {
        try await folder.expectFailure(from: ReleaseServer(FakeRelease("2026.12.12", script: script, in: folder)))
    }

    @Test("Не ставится и выпуск, в котором программу нельзя распаковать или запустить")
    func refusesAnUnusableArchive() async throws {
        let foreign = folder.url.appending(path: "foreign")
        try FileManager.default.createDirectory(at: foreign, withIntermediateDirectories: false)
        try Data("не программа".utf8).write(to: foreign.appending(path: "README.txt"))

        for release in [
            FakeRelease("2026.12.12", archive: Data("не архив".utf8)),
            FakeRelease("2026.12.12", archive: try await folder.zip(foreign)),
            try await FakeRelease("2026.12.12", permissions: 0o644, in: folder),
        ] {
            try await folder.expectFailure(from: ReleaseServer(release))
        }
    }

    @Test("Зависшая программа не ждётся вечно и останавливается")
    func stopsAHungProgram() async throws {
        let script = "echo $$ >> '\(folder.url.path)/numbers'; trap '' TERM; while true; do sleep 1; done"
        let server = try await ReleaseServer(FakeRelease("2026.12.12", script: script, in: folder))

        try await folder.expectFailure(from: server, trialLimit: .seconds(2))

        #expect(try folder.lines(of: "numbers").count == 1)
        #expect(try await stops(folder.running))
    }

    // MARK: Нет связи

    @Test("8.3. Без интернета работает прежняя версия", arguments: [
        URLError.Code.notConnectedToInternet, .cannotFindHost, .timedOut, .secureConnectionFailed,
    ])
    func staysWithTheOldVersionWithoutInternet(code: URLError.Code) async throws {
        try await folder.expectFailure(asking: .fake(error: URLError(code)))
    }

    @Test("Если GitHub отвечает странно, работает прежняя версия", arguments: [
        ("https://github.com/yt-dlp/yt-dlp/releases/latest", 404),
        ("https://github.com/yt-dlp/yt-dlp/releases/tag/nightly", 200),
        ("https://github.com/yt-dlp/yt-dlp/releases/tag/2026..12", 200),
        ("https://example.com/yt-dlp/yt-dlp/releases/tag/2026.12.12", 200),
    ])
    func refusesAStrangeAnswer(address: String, status: Int) async throws {
        try await folder.expectFailure(asking: .fake(address: address, status: status))
    }

    @Test("8.3. Если сервер с файлами недоступен, ошибка приходит сразу")
    func noticesAClosedPort() async throws {
        let start = ContinuousClock.now
        // Первый порт всегда закрыт.
        try await folder.expectFailure(from: URL(string: "http://127.0.0.1:1")!)

        #expect(ContinuousClock.now - start < .seconds(5))
    }

    enum Trouble: CaseIterable {
        case notFound, serverError, cut, silence
    }

    @Test("8.3. Связь оборвалась или пропала на любом из файлов: недокачанное удаляется", arguments: Trouble.allCases, 0..<3)
    func survivesABadConnection(trouble: Trouble, fileNumber: Int) async throws {
        let release = try await FakeRelease("2026.12.12", extra: .random(300_000), in: folder)
        let server = try await ReleaseServer { file in
            guard file == release.files[fileNumber], case .file(let data) = release.answer(file) else { return release.answer(file) }
            return switch trouble {
            case .notFound: .error("404 Not Found")
            case .serverError: .error("503 Service Unavailable")
            case .cut: .cut(data)
            case .silence: .silence(data)
            }
        }

        let start = ContinuousClock.now
        try await folder.expectFailure(from: server, silence: 2)

        #expect(ContinuousClock.now - start < .seconds(10))
        #expect(server.files.all == Array(release.files.prefix(fileNumber + 1)))
    }

    @Test("Если вместо маленького файла идёт что-то большое, загрузка прекращается")
    func refusesAHugeAnswer() async throws {
        let release = try await FakeRelease("2026.12.12", in: folder)
        let server = try await ReleaseServer { file in
            file.hasSuffix("SUMS") ? .file(release.sums + Data(count: 3_000_000)) : release.answer(file)
        }

        let reason = try await folder.expectFailure(from: server)

        #expect(reason.contains("SHA2-256SUMS"))
        #expect(server.files.all.count == 1)
    }

    @Test("После неудачи следующая попытка ставит свежую версию")
    func succeedsOnTheNextAttempt() async throws {
        let release = try await FakeRelease("2026.12.12", in: folder)
        let attempts = Collected<String>()
        let server = try await ReleaseServer { file in
            guard file.hasSuffix(".zip") else { return release.answer(file) }
            attempts.append(file)
            return attempts.all.count == 1 ? .cut(release.archive) : .file(release.archive)
        }
        try await folder.expectFailure(from: server)

        #expect(await folder.library(latest: "2026.12.12", from: server.url).update() == .installed(version: "2026.12.12"))
        #expect(folder.names(in: folder.updates) == ["2026.12.12"])
    }

    // MARK: Папка недоступна

    @Test("Если папку нельзя создать, работает прежняя версия, а с сервера ничего не скачивается")
    func survivesAnUnavailableFolder() async throws {
        let locked = folder.url.appending(path: "закрыто")
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o555])
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        let occupied = folder.url.appending(path: "занято")
        try Data("чужой файл".utf8).write(to: occupied)
        let server = try await ReleaseServer(FakeRelease("2026.12.12", in: folder))

        for updates in [locked.appending(path: "updates"), occupied] {
            folder.library(latest: "2026.12.12", from: server.url, updates: updates).removeLeftovers()
            try await folder.expectFailure(from: server, updates: updates)
        }

        #expect(server.files.all.isEmpty)
        #expect(try Data(contentsOf: occupied) == Data("чужой файл".utf8))
    }
}

/// Кончилось место на диске. macOS подключает пробный диск больше секунды, а на занятом компьютере больше десяти.
@Suite(.timeLimit(.minutes(5)))
struct YtDlpUpdateFullDiskTests {
    let folder = try! TemporaryFolder()

    @Test("Не хватило места архиву или тому, что в нём: работает прежняя версия, место освобождается")
    func survivesAFullDisk() async throws {
        // Случайные данные не сжимаются, поэтому места не хватит уже архиву. Нули сжимаются, и его не хватит при распаковке.
        let heavy = try await FakeRelease("2026.12.12", extra: .random(12_000_000), in: folder)
        let light = try await FakeRelease("2026.12.12", extra: Data(count: 60_000_000), in: folder)
        #expect(light.archive.count < 1_000_000)

        try await TestDisk.use(.macOS) { disk in
            let updates = try disk.makeFolder()
            try Data(count: 30_000_000).write(to: updates.deletingLastPathComponent().appending(path: "заполнитель"))
            let free = try freeSpace(at: updates)
            #expect((2_000_000..<11_000_000).contains(free))

            for release in [heavy, light] {
                let server = try await ReleaseServer(release)
                let reason = try await folder.expectFailure(from: server, updates: updates)

                #expect(reason.contains("space") || reason.contains("NSPOSIXErrorDomain 28"))
                #expect(server.files.all == release.files)
                #expect(try freeSpace(at: updates) > free - 1_000_000)
            }
        }
    }

    private func freeSpace(at folder: URL) throws -> Int {
        let values = try URL(filePath: folder.path).resourceValues(forKeys: [.volumeAvailableCapacityKey])
        return try #require(values.volumeAvailableCapacity)
    }
}

extension TemporaryFolder {
    /// Пробует обновить приложение с версии 2026.11.10 до 2026.12.12 и убеждается, что оно осталось при своей.
    /// Возвращает причину отказа.
    @discardableResult
    fileprivate func expectFailure(
        from server: ReleaseServer, silence: TimeInterval = 30, trialLimit: Duration = .seconds(60), updates: URL? = nil
    ) async throws -> String {
        try await expectFailure(from: server.url, silence: silence, trialLimit: trialLimit, updates: updates)
    }

    @discardableResult
    fileprivate func expectFailure(
        from server: URL, silence: TimeInterval = 30, trialLimit: Duration = .seconds(60), updates: URL? = nil
    ) async throws -> String {
        try await expectFailure(
            of: library(latest: "2026.12.12", from: server, silence: silence, trialLimit: trialLimit, updates: updates),
            updates: updates
        )
    }

    /// То же, но подводит уже сама страница выпусков.
    fileprivate func expectFailure(asking releases: GitHubReleases) async throws {
        _ = try await expectFailure(
            of: YtDlpLibrary(bundled: bundled, updates: updates, source: YtDlpSource(releases: releases)), updates: nil
        )
    }

    private func expectFailure(of library: YtDlpLibrary, updates: URL?) async throws -> String {
        try bundle("2026.11.10")

        let result = await library.update()

        #expect(names(in: updates ?? self.updates) == [])
        #expect(library.program() == bundled.appending(path: "yt-dlp_macos"))
        #expect(try await version(of: library.program()) == "2026.11.10")
        guard case .failed(let reason) = result else {
            Issue.record("Вместо отказа \(result)")
            return ""
        }
        #expect(!reason.isEmpty)
        // В пути к папке бывает имя человека, поэтому в причине его быть не должно.
        #expect(!reason.contains((updates ?? self.updates).path))
        return reason
    }

    /// Какие программы ещё работают из тех, что записали свои номера в файл numbers.
    func running() throws -> [pid_t] {
        guard has("numbers") else { return [] }
        return try lines(of: "numbers").compactMap { pid_t($0) }.filter { kill($0, 0) == 0 }
    }
}

extension Data {
    static func random(_ count: Int) -> Data {
        var data = Data(count: count)
        data.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, $0.count) }
        return data
    }
}
