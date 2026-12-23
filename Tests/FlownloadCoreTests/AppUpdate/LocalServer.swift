import Foundation
import Network

/// Сервер на этом же компьютере. Показывает, что на самом деле уходит в сеть, а сам в интернет не ходит.
final class LocalServer: Sendable {
    let url: URL
    /// Полученные запросы целиком, с заголовками.
    let requests = Collected<String>()
    /// Запросы, ответа на которые не стали ждать.
    let abandoned = Collected<String>()
    private let listener: NWListener

    /// - Parameter answer: что ответить на запрос. Пусто, если надо молчать.
    init(answer: @escaping @Sendable (_ request: String) -> String?) async throws {
        let onlyThisComputer = NWParameters.tcp
        onlyThisComputer.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: onlyThisComputer)
        let queue = DispatchQueue(label: "LocalServer", attributes: .concurrent)

        listener.newConnectionHandler = { [requests, abandoned] connection in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                guard let data else { return connection.cancel() }
                let request = String(decoding: data, as: UTF8.self)
                requests.append(request)
                if let answer = answer(request) {
                    connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in connection.cancel() })
                } else {
                    connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { _, _, _, _ in
                        abandoned.append(request)
                        connection.cancel()
                    }
                }
            }
            connection.start(queue: queue)
        }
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
        url = URL(string: "http://127.0.0.1:\(port)")!
    }

    deinit {
        listener.cancel()
    }
}
