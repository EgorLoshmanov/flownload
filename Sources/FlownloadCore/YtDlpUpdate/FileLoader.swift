import Foundation

/// Скачивает файлы по частям сразу на диск. О человеке сервер не узнаёт ничего.
struct FileLoader {
    /// Сколько секунд сервер может молчать. На всю загрузку предела нет: связь бывает медленной.
    let silence: TimeInterval

    /// - Parameter limit: сколько байт может быть в файле. Без предела сервер, который шлёт данные без конца, занял бы весь диск.
    func load(_ address: URL, to file: URL, limit: Int) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        // Без этого macOS сама добавит в запрос языки из настроек человека.
        configuration.httpAdditionalHeaders = ["Accept-Language": "en"]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        // Отсчёт до `timeoutInterval` начинается заново с каждой порцией данных.
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: silence)
        request.httpShouldHandleCookies = false
        request.setValue("Flownload", forHTTPHeaderField: "User-Agent")

        let name = address.lastPathComponent
        do {
            let (bytes, response) = try await session.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { throw YtDlpUpdateFailure(reason: "\(name): status \(status)") }

            try Data().write(to: file)
            let output = try FileHandle(forWritingTo: file)
            defer { try? output.close() }
            var size = 0
            var part: [UInt8] = []
            part.reserveCapacity(1 << 16)
            for try await byte in bytes {
                part.append(byte)
                guard part.count == 1 << 16 else { continue }
                size += part.count
                guard size <= limit else { throw YtDlpUpdateFailure(reason: "\(name): too big") }
                try output.write(contentsOf: part)
                part.removeAll(keepingCapacity: true)
            }
            try output.write(contentsOf: part)
        } catch let error as URLError {
            throw YtDlpUpdateFailure(reason: "\(name): URLError \(error.code.rawValue)")
        }
    }
}
