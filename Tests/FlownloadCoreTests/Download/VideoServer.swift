import Foundation
import Network

/// Раздаёт картинку и звук вместо YouTube. Работает на этом же компьютере, в интернет не ходит.
///
/// `ReleaseServer` отдаёт файлы только с начала, а yt-dlp после обрыва просит продолжить с того же места.
final class VideoServer: Sendable {
    /// Просьба отдать файл начиная с какого-то байта.
    struct Request: Equatable, Sendable {
        /// Из какого ответа yt-dlp взята ссылка: 1 — из первого, 2 — из второго.
        let answer: Int
        /// Номер формата, например «137».
        let format: String
        let start: Int
    }

    enum Reply: Sendable {
        case data
        /// Ответ без файла, например «403 Forbidden».
        case error(String)
        /// Столько байт, а потом связь обрывается.
        case cut(after: Int)
        /// Столько байт, а потом сервер молчит.
        case silence(after: Int)
    }

    /// Решает, что ответить. `attempt` — в который раз просят этот файл по этой ссылке, начиная с 1.
    typealias Rule = @Sendable (_ request: Request, _ attempt: Int) -> Reply

    let url: URL
    let requests = Collected<Request>()
    private let files: [String: Data]
    private let rule: Rule
    private let listener: NWListener

    /// - Parameter files: содержимое файлов по номерам форматов.
    init(files: [String: Data], rule: @escaping Rule) async throws {
        let onlyThisComputer = NWParameters.tcp
        onlyThisComputer.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: onlyThisComputer)
        let queue = DispatchQueue(label: "VideoServer", attributes: .concurrent)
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
        self.files = files
        self.rule = rule
        self.listener = listener
        url = URL(string: "http://127.0.0.1:\(port)")!
        listener.newConnectionHandler = { [weak self] connection in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
                guard let self, let data else { return connection.cancel() }
                self.reply(to: String(decoding: data, as: UTF8.self), on: connection)
            }
            connection.start(queue: queue)
        }
    }

    deinit {
        listener.cancel()
    }

    private func reply(to text: String, on connection: NWConnection) {
        guard let path = text.firstMatch(of: #/^GET /(\d+)/(\S+) /#), let file = files[String(path.2)] else {
            return finish(connection, with: head("404 Not Found", length: 0))
        }
        let range = text.firstMatch(of: #/\r\n[Rr]ange: bytes=(\d+)-(\d*)/#)
        let start = range.flatMap { Int($0.1) } ?? 0
        let end = min(range.flatMap { Int($0.2) } ?? .max, file.count - 1)
        let request = Request(answer: Int(path.1)!, format: String(path.2), start: start)
        requests.append(request)
        let attempt = requests.all.count { $0.answer == request.answer && $0.format == request.format }

        guard start <= end else { return finish(connection, with: head("416 Range Not Satisfiable", length: 0)) }
        let body = file[start...end]
        let beginning = head(
            range == nil ? "200 OK" : "206 Partial Content", length: body.count,
            "Content-Range: bytes \(start)-\(end)/\(file.count)"
        )
        switch rule(request, attempt) {
        case .data:
            finish(connection, with: beginning + body)
        case .error(let status):
            finish(connection, with: head(status, length: 0))
        case .cut(let count):
            finish(connection, with: beginning + body.prefix(count))
        case .silence(let count):
            connection.send(content: beginning + body.prefix(count), completion: .idempotent)
            // Ждём, пока yt-dlp не надоест ждать.
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { _, _, _, _ in connection.cancel() }
        }
    }

    private func finish(_ connection: NWConnection, with data: Data) {
        connection.send(content: data, completion: .contentProcessed { _ in connection.cancel() })
    }

    private func head(_ status: String, length: Int, _ headers: String...) -> Data {
        let lines = ["HTTP/1.1 \(status)", "Content-Length: \(length)", "Connection: close"] + headers
        return Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
    }
}
