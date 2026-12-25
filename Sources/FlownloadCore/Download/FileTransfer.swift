import Foundation
import os

/// Скачивает файлы YouTube по готовому ответу yt-dlp.
struct FileTransfer {
    let ytDlp: YtDlp
    /// Папка для файлов. Недокачанный файл остаётся в ней, и следующий вызов `load` его продолжит.
    let folder: URL
    let silence: Double
    let pause: Double
    let onProgress: @Sendable (DownloadProgress) -> Void
    private let state = OSAllocatedUnfairLock(initialState: TransferState())

    /// Сколько байт скачано за все вызовы.
    var downloaded: Double { state.withLock(\.downloaded) }

    /// Возвращает файлы в том же порядке, что и `formats`.
    ///
    /// Бросает `YtDlpFailure`, `CancellationError` или, если связь пропала надолго, `Problem.noInternet`.
    func load(_ formats: [YtDlpFormat], from answer: YtDlpAnswer) async throws -> [URL] {
        let sizes = formats.compactMap { format in format.bytes.map { (format.id, $0) } }
        state.withLock { $0.begin(sizes: Dictionary(uniqueKeysWithValues: sizes)) }

        let info = folder.appending(path: "info.json")
        // Внутри есть адрес человека в интернете, поэтому файл живёт, только пока работает yt-dlp.
        defer { try? FileManager.default.removeItem(at: info) }
        try answer.info(for: formats).write(to: info)

        let arguments = [
            "--load-info-json", info.path, "-f", formats.map(\.id).joined(separator: ","), "--abort-on-error",
            // Размер в имени не даст продолжить один файл другим, если в новом ответе номера форматов поменялись.
            "-P", "home:\(folder.path)", "-o", "%(format_id)s-%(filesize)s.%(ext)s",
            // Соединяет файлы само приложение.
            "--fixup", "never",
            // После обрыва yt-dlp пробует снова и снова, а сколько терпеть, решает `waitForSilence`.
            "--retries", "infinite", "--retry-sleep", "\(pause)", "--socket-timeout", "\(silence / 3)",
        ] + TransferReport.arguments
        let outcome = try await withThrowingTaskGroup(of: ExternalProgram.Outcome.self) { group in
            group.addTask { try await ytDlp.run(arguments) { read($0) } }
            group.addTask {
                try await waitForSilence()
                throw Problem.noInternet
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }

        guard outcome.succeeded else { throw YtDlpFailure(outcome) }
        guard let paths = state.withLock({ $0.paths(of: formats) }) else {
            throw YtDlpFailure(exitCode: 0, message: "Some files are missing: \(outcome.output.suffix(500))")
        }
        return paths.map { URL(filePath: $0) }
    }

    private func read(_ line: ExternalProgram.Line) {
        guard case .output(let text) = line, let report = TransferReport(text) else { return }
        if let progress = state.withLock({ $0.read(report, now: Self.now) }) { onProgress(progress) }
    }

    /// Возвращается, когда ничего нового нет слишком долго.
    private func waitForSilence() async throws {
        while true {
            let quiet = state.withLock { $0.silence(now: Self.now) }
            if quiet >= silence { return }
            try await Task.sleep(for: .seconds(silence - quiet))
        }
    }

    /// Пока Mac спит, эти часы стоят, поэтому сон не считается ни тишиной, ни низкой скоростью.
    private static var now: Double { ProcessInfo.processInfo.systemUptime }
}

extension YtDlpAnswer {
    /// Ответ, в котором осталось только нужное, чтобы скачать эти форматы.
    ///
    /// Адреса страницы в нём нет нарочно. С ним yt-dlp после любой ошибки сам спросил бы YouTube заново
    /// и скачал бы форматы с теми же номерами, хотя в новом ответе под ними может быть другая озвучка.
    func info(for formats: [YtDlpFormat]) throws -> Data {
        let whole = try JSONSerialization.jsonObject(with: json) as? [String: Any] ?? [:]
        var info = whole.filter { ["id", "title", "extractor", "extractor_key"].contains($0.key) }
        info["formats"] = (whole["formats"] as? [Any] ?? []).filter { format in
            let id = (format as? [String: Any])?["format_id"] as? String
            return formats.contains { $0.id == id }
        }
        return try JSONSerialization.data(withJSONObject: info)
    }
}
