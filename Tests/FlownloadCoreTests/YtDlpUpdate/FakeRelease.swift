import CryptoKit
@testable import FlownloadCore
import Foundation
import Security
import TestSupport

/// Пробный ключ вместо ключа авторов yt-dlp. Создаётся при каждом запуске тестов и живёт только в памяти.
final class TestKey: @unchecked Sendable {
    static let trusted = TestKey()
    static let foreign = TestKey()

    private let key: SecKey
    /// Открытая часть, записана так же, как ключ авторов yt-dlp в коде.
    let publicKey: Data

    private init() {
        key = SecKeyCreateRandomKey([kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as CFDictionary, nil)!
        publicKey = SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(key)!, nil)! as Data
    }

    /// Подписывает так же, как gpg.
    /// - Parameter kind: версия 4, двоичная подпись, RSA, SHA-512. Другие числа нужны, чтобы проверить отказ.
    func sign(_ content: Data, kind: [UInt8] = [4, 0, 1, 10]) -> Data {
        // Дальше подписанные сведения: их длина и одно поле из 6 байт, время подписи.
        let details = kind + [0, 6, 5, 2, 0x6B, 0x1D, 0xE3, 0xBA]
        let digest = Data(SHA512.hash(data: content + details + [4, 0xFF, 0, 0, 0, UInt8(details.count)]))
        let value = SecKeyCreateSignature(key, .rsaSignatureDigestPKCS1v15SHA512, digest as CFData, nil)! as Data
        // Число записывается без нулей в начале, перед ним его длина в битах.
        let number = value.drop { $0 == 0 }
        let bits = number.count * 8 - number.first!.leadingZeroBitCount
        let body = details + [0, 0] + digest.prefix(2) + [UInt8(bits >> 8), UInt8(bits & 0xFF)] + number
        return Data([0x89, UInt8(body.count >> 8), UInt8(body.count & 0xFF)] + body)
    }
}

/// Выпуск yt-dlp, в котором вместо программы сценарий, а подпись сделана пробным ключом.
struct FakeRelease: Sendable {
    let version: String
    var archive: Data
    var sums: Data
    var signature: Data

    /// - Parameters:
    ///   - script: что делает программа. Обычно она печатает номер версии.
    ///   - extra: ещё один файл в архиве, чтобы тот был побольше.
    init(_ version: String, script: String? = nil, permissions: Int = 0o755, extra: Data = Data(), in folder: TemporaryFolder) async throws {
        let content = folder.url.appending(path: "release-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: content) }
        try folder.makeCopy(of: version, at: content, script: script)
        try FileManager.default.setAttributes(
            [.posixPermissions: permissions], ofItemAtPath: content.appending(path: "yt-dlp_macos").path
        )
        try extra.write(to: content.appending(path: "_internal/extra"))
        self.init(version, archive: try await folder.zip(content))
    }

    init(_ version: String, archive: Data) {
        self.version = version
        self.archive = archive
        sums = Self.sums(of: archive)
        signature = TestKey.trusted.sign(sums)
    }

    /// Список сумм, как в настоящем выпуске: нужный архив стоит среди других файлов с похожими названиями.
    static func sums(of archive: Data) -> Data {
        func line(_ name: String, _ content: Data) -> String {
            SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined() + "  \(name)\n"
        }
        return Data((line("yt-dlp", Data()) + line("yt-dlp_macos", Data()) + line("yt-dlp_macos.zip", archive)
            + line("yt-dlp_macos.zip.sig", Data()) + line("yt-dlp_win.zip", Data())).utf8)
    }

    /// Ответ сервера на просьбу о файле этого выпуска.
    func answer(_ file: String) -> ReleaseServer.Answer {
        switch file {
        case "\(version)/SHA2-256SUMS": .file(sums)
        case "\(version)/SHA2-256SUMS.sig": .file(signature)
        case "\(version)/yt-dlp_macos.zip": .file(archive)
        default: .error("404 Not Found")
        }
    }

    /// Названия всех трёх файлов в том порядке, в котором их нужно скачивать.
    var files: [String] {
        ["SHA2-256SUMS", "SHA2-256SUMS.sig", "yt-dlp_macos.zip"].map { "\(version)/\($0)" }
    }
}

extension ReleaseServer {
    /// Сервер, который без сбоев отдаёт один выпуск.
    convenience init(_ release: FakeRelease) async throws {
        try await self.init { release.answer($0) }
    }
}

/// Приложение в миниатюре: встроенный yt-dlp и папка для скачанных версий.
extension TemporaryFolder {
    var bundled: URL { url.appending(path: "bundled") }
    var updates: URL { url.appending(path: "updates") }

    /// Копия yt-dlp: сценарий вместо программы и рядом файл, без которого он не работает.
    func makeCopy(of version: String, at folder: URL, script: String? = nil) throws {
        let parts = folder.appending(path: "_internal")
        try FileManager.default.createDirectory(at: parts, withIntermediateDirectories: true)
        try Data("\(version)\n".utf8).write(to: parts.appending(path: "version"))
        let script = "#!/bin/bash\n" + (script ?? #"cat "$(dirname "$0")/_internal/version""#) + "\n"
        let program = folder.appending(path: "yt-dlp_macos")
        try Data(script.utf8).write(to: program)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
    }

    /// Кладёт yt-dlp внутрь приложения. По `version.txt` оно узнаёт номер версии.
    func bundle(_ version: String) throws {
        try makeCopy(of: version, at: bundled)
        try Data("\(version)\n".utf8).write(to: bundled.appending(path: "version.txt"))
    }

    /// Кладёт yt-dlp туда, куда его ставит обновление.
    func install(_ version: String) throws {
        try makeCopy(of: version, at: updates.appending(path: version))
    }

    /// Запускает эту копию yt-dlp так, будто она скачивает видео. Работает, пока не появится файл finish,
    /// и, как настоящий yt-dlp, часть своих файлов читает только под конец.
    func startDownload(with version: String, at folder: URL) async throws -> Task<ExternalProgram.Outcome, any Error> {
        try makeCopy(of: version, at: folder, script: """
            touch '\(url.path)/started'
            while [ ! -e '\(url.path)/finish' ]; do sleep 0.05; done
            cat "$(dirname "$0")/_internal/version"
            """)
        let download = Task { try await ExternalProgram(url: folder.appending(path: "yt-dlp_macos")).run([]) }
        while !has("started") { try await Task.sleep(for: .milliseconds(10)) }
        return download
    }

    func finishDownload() throws {
        try Data().write(to: url.appending(path: "finish"))
    }

    /// Приложение, которое берёт файлы у своего сервера, а последним выпуском считает указанный.
    func library(
        latest version: String, from server: URL, silence: TimeInterval = 30, trialLimit: Duration = .seconds(60),
        updates: URL? = nil
    ) -> YtDlpLibrary {
        YtDlpLibrary(
            bundled: bundled, updates: updates ?? self.updates,
            source: YtDlpSource(
                releases: .fake(address: "https://github.com/yt-dlp/yt-dlp/releases/tag/\(version)"),
                files: server, key: TestKey.trusted.publicKey, silence: silence, trialLimit: trialLimit
            )
        )
    }

    func has(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: url.appending(path: name).path)
    }

    /// Имена всего, что лежит в папке. Если её нет, список пуст.
    func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    func zip(_ content: URL) async throws -> Data {
        let archive = content.appendingPathExtension("zip")
        defer { try? FileManager.default.removeItem(at: archive) }
        let ditto = ExternalProgram(url: URL(filePath: "/usr/bin/ditto"))
        let outcome = try await ditto.run(["-c", "-k", "--norsrc", "--noextattr", content.path, archive.path])
        guard outcome.succeeded else { throw CocoaError(.fileWriteUnknown) }
        return try Data(contentsOf: archive)
    }
}

/// Какой версией называет себя программа.
func version(of program: URL) async throws -> String {
    try await ExternalProgram(url: program).run(["--version"]).output.trimmingCharacters(in: .newlines)
}
