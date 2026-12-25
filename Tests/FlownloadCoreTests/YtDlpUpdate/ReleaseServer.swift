import Foundation
import Network

/// Раздаёт файлы выпуска вместо GitHub. Работает на этом же компьютере, в интернет не ходит.
///
/// `LocalServer` отвечает только текстом и сразу целиком, а здесь нужны архивы, медленная связь и обрывы.
final class ReleaseServer: Sendable {
    enum Answer: Sendable {
        case file(Data)
        /// Ответ без файла, например «404 Not Found».
        case error(String)
        /// Половина файла, а потом связь обрывается.
        case cut(Data)
        /// Половина файла, а потом сервер молчит.
        case silence(Data)
        /// Весь файл, но частями, с паузой после каждой.
        case slow(Data, parts: Int, pause: TimeInterval)
    }

    let url: URL
    /// Запросы целиком, с заголовками.
    let requests = Collected<String>()
    /// Файлы, которые у сервера просили, по порядку, например «2026.12.12/SHA2-256SUMS».
    let files = Collected<String>()
    /// Файлы, на которых сервер замолчал, а приложение перестало ждать.
    let abandoned = Collected<String>()
    private let listener: NWListener
    private let queue: DispatchQueue

    /// - Parameter answer: что ответить на просьбу о файле.
    init(answer: @escaping @Sendable (_ file: String) -> Answer) async throws {
        let onlyThisComputer = NWParameters.tcp
        onlyThisComputer.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: onlyThisComputer)
        let queue = DispatchQueue(label: "ReleaseServer", attributes: .concurrent)
        // Без обработчика сервер не запускается, а настоящий появится чуть ниже, когда станет известен адрес.
        listener.newConnectionHandler = { $0.cancel() }
        let port = try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready: continuation.resume(returning: listener.port!.rawValue)
                case .failed(let error): continuation.resume(throwing: error)
                default: return
                }
                listener.stateUpdateHandler = nil
            }
            listener.start(queue: queue)
        }
        self.listener = listener
        self.queue = queue
        url = URL(string: "http://127.0.0.1:\(port)")!
        listener.newConnectionHandler = { [weak self] connection in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
                guard let self, let data else { return connection.cancel() }
                self.reply(to: String(decoding: data, as: UTF8.self), on: connection, answer: answer)
            }
            connection.start(queue: queue)
        }
    }

    deinit {
        listener.cancel()
    }

    /// Как и GitHub, сначала отправляет за файлом по другому адресу, а отдаёт его уже там.
    private func reply(to request: String, on connection: NWConnection, answer: (String) -> Answer) {
        requests.append(request)
        let path = String(request.split(separator: " ")[1].dropFirst())
        guard path.hasPrefix("storage/") else {
            return send([head("302 Found", length: 0, "Location: /storage/\(path)")], on: connection)
        }
        let file = String(path.dropFirst("storage/".count))
        files.append(file)
        switch answer(file) {
        case .file(let data):
            send([head("200 OK", length: data.count) + data], on: connection)
        case .error(let status):
            send([head(status, length: 0)], on: connection)
        case .cut(let data):
            send([head("200 OK", length: data.count) + data.prefix(data.count / 2)], on: connection)
        case .silence(let data):
            connection.send(
                content: head("200 OK", length: data.count) + data.prefix(data.count / 2), completion: .idempotent
            )
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { [abandoned] _, _, _, _ in
                abandoned.append(file)
                connection.cancel()
            }
        case .slow(let data, let parts, let pause):
            let size = (data.count + parts - 1) / parts
            let pieces = stride(from: 0, to: data.count, by: size).map { data.dropFirst($0).prefix(size) }
            send([head("200 OK", length: data.count)] + pieces, pause: pause, on: connection)
        }
    }

    private func head(_ status: String, length: Int, _ headers: String...) -> Data {
        let lines = ["HTTP/1.1 \(status)", "Content-Length: \(length)", "Connection: close", "Set-Cookie: person=1"] + headers
        return Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
    }

    /// Отправляет части по очереди и закрывает связь.
    private func send(_ parts: [Data], pause: TimeInterval = 0, on connection: NWConnection) {
        guard let part = parts.first else { return connection.cancel() }
        connection.send(content: part, completion: .contentProcessed { [self] error in
            if error != nil { return connection.cancel() }
            queue.asyncAfter(deadline: .now() + pause) { self.send(Array(parts.dropFirst()), pause: pause, on: connection) }
        })
    }
}
