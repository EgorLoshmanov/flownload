import CryptoKit
import Foundation

/// Скачивает один выпуск yt-dlp, проверяет его и ставит рядом с прежними версиями.
struct YtDlpInstallation {
    /// Начало имени у папки, в которой идёт работа. Если приложение аварийно закроется, по нему её узнают и уберут.
    static let unfinishedPrefix = ".unfinished-"

    private let name: String
    private let version: VersionNumber
    private let source: YtDlpSource
    private let updates: URL
    /// Всё недоделанное лежит здесь и исчезает при любом завершении.
    private let work: URL

    /// - Parameter name: название выпуска на GitHub, например «2026.12.12».
    init(of name: String, version: VersionNumber, from source: YtDlpSource, to updates: URL) {
        self.name = name
        self.version = version
        self.source = source
        self.updates = updates
        work = updates.appending(path: Self.unfinishedPrefix + UUID().uuidString)
    }

    func run() async throws {
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let archive = try await loadArchive(checkedWith: loadSums())
        let copy = YtDlpCopy(folder: work.appending(path: "yt-dlp"), version: version)
        try await unpack(archive, to: copy)
        try await tryOut(copy)
        try place(copy)
    }

    /// Контрольные суммы, под которыми стоит подпись авторов yt-dlp.
    private func loadSums() async throws -> Data {
        let sums = try Data(contentsOf: await load("SHA2-256SUMS", limit: 1 << 20))
        let signature = try Data(contentsOf: await load("SHA2-256SUMS.sig", limit: 1 << 20))
        guard ReleaseSignature.isValid(signature, of: sums, key: source.key) else {
            throw YtDlpUpdateFailure(reason: "SHA2-256SUMS: wrong signature")
        }
        return sums
    }

    private func loadArchive(checkedWith sums: Data) async throws -> URL {
        let archiveName = "yt-dlp_macos.zip"
        // В каждой строке сумма и название файла.
        let lines = String(decoding: sums, as: UTF8.self).split(whereSeparator: \.isNewline).map { $0.split(separator: " ") }
        guard let expected = lines.first(where: { $0.count == 2 && $0[1] == archiveName })?[0] else {
            throw YtDlpUpdateFailure(reason: "\(archiveName): no checksum")
        }
        let archive = try await load(archiveName, limit: 1 << 30)
        let actual = SHA256.hash(data: try Data(contentsOf: archive, options: .mappedIfSafe))
        guard actual.map({ String(format: "%02x", $0) }).joined() == expected else {
            throw YtDlpUpdateFailure(reason: "\(archiveName): wrong checksum")
        }
        return archive
    }

    private func load(_ file: String, limit: Int) async throws -> URL {
        let place = work.appending(path: file)
        try await FileLoader(silence: source.silence).load(source.files.appending(path: "\(name)/\(file)"), to: place, limit: limit)
        return place
    }

    private func unpack(_ archive: URL, to copy: YtDlpCopy) async throws {
        let ditto = ExternalProgram(url: URL(filePath: "/usr/bin/ditto"))
        let outcome = try await ditto.run(["-x", "-k", archive.path, copy.folder.path])
        guard outcome.succeeded else {
            throw YtDlpUpdateFailure(reason: "cannot unpack the archive: \(outcome.errors.replacing(work.path, with: ""))")
        }
    }

    /// Пробный запуск. Номер версии должен быть обещанным: иначе за новый выпуск можно выдать старый с настоящей подписью.
    /// Заодно macOS проверяет новую программу, и при первой загрузке человеку не придётся этого ждать.
    private func tryOut(_ copy: YtDlpCopy) async throws {
        let outcome = try await withThrowingTaskGroup(of: ExternalProgram.Outcome.self) { group in
            group.addTask { try await ExternalProgram(url: copy.program).run(["--version"]) }
            group.addTask {
                try await Task.sleep(for: source.trialLimit)
                throw YtDlpUpdateFailure(reason: "yt-dlp \(name) does not answer")
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }
        let answer = outcome.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard outcome.succeeded, VersionNumber(answer) == version else {
            throw YtDlpUpdateFailure(
                reason: "yt-dlp \(name) does not work: exit code \(outcome.exitCode), version «\(answer.prefix(100))»"
            )
        }
    }

    /// Переносит готовую папку одним действием, поэтому под своим номером версия появляется сразу целиком.
    private func place(_ copy: YtDlpCopy) throws {
        // Сначала всё должно оказаться на диске, а не в памяти. Иначе, если компьютер внезапно выключится,
        // под номером версии останутся пустые файлы.
        _ = sync_volume_np(copy.folder.path, SYNC_VOLUME_FULLSYNC | SYNC_VOLUME_WAIT)

        let files = FileManager.default
        let target = YtDlpCopy(folder: updates.appending(path: name), version: version)
        do {
            try files.moveItem(at: copy.folder, to: target.folder)
        } catch {
            // Место занято. Исправную версию туда только что поставила вторая открытая копия приложения.
            if target.isIntact { return }
            try files.moveItem(at: target.folder, to: work.appending(path: "broken"))
            try files.moveItem(at: copy.folder, to: target.folder)
        }
    }
}
