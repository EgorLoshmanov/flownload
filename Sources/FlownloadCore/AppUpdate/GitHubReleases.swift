import Foundation

/// Узнаёт последний выпуск на GitHub. Этим же воспользуется обновление yt-dlp.
///
/// Обычный API GitHub не подходит: он отвечает только 60 раз в час на всех, кто сидит за одним адресом.
/// Поэтому приложение открывает страницу последнего выпуска и смотрит, куда она переадресует.
public struct GitHubReleases: Sendable {
    /// Как отправить запрос. По умолчанию через URLSession, в тестах подставной.
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    /// GitHub ответил, но не страницей выпуска: нет проекта, нет выпусков, у выпуска нет номера версии или адрес чужой.
    public struct NoRelease: Error, Equatable {
        /// Код ответа, например 404.
        public let status: Int?
        /// Адрес, на котором закончилась переадресация.
        public let address: URL?
    }

    private let transport: Transport

    public init(transport: @escaping Transport = network) {
        self.transport = transport
    }

    /// Последний выпуск, номер версии всегда без «v». Если узнать его не вышло, бросает `NoRelease` или ошибку сети.
    /// - Parameter repository: владелец и название, например «yt-dlp/yt-dlp».
    public func latest(of repository: String) async throws -> AppRelease {
        let address = URL(string: "https://github.com")!.appending(path: "\(repository)/releases/latest")
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "HEAD"
        request.httpShouldHandleCookies = false
        request.setValue("Flownload", forHTTPHeaderField: "User-Agent")

        let (_, response) = try await transport(request)

        // По этой ссылке перейдёт человек, поэтому адрес проверяется целиком. Владелец и название могут быть другими:
        // если проект переименовали, GitHub сам ведёт на новый адрес.
        let releasePage = #/https://github\.com/[a-zA-Z0-9_-]+/[a-zA-Z0-9._-]+/releases/tag/v?([0-9][0-9.]*)/#
        let status = (response as? HTTPURLResponse)?.statusCode
        guard status == 200, let page = response.url, let match = page.absoluteString.wholeMatch(of: releasePage) else {
            throw NoRelease(status: status, address: response.url)
        }
        return AppRelease(version: String(match.1), page: page)
    }

    /// Отправляет запрос через URLSession и ничего не запоминает.
    /// На всё вместе с переадресацией уходит не больше времени, чем указано в запросе.
    public static let network: Transport = { request in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = request.timeoutInterval
        // Без этого macOS сама добавит в запрос языки из настроек человека.
        configuration.httpAdditionalHeaders = ["Accept-Language": "en"]
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        return try await session.data(for: request)
    }
}
