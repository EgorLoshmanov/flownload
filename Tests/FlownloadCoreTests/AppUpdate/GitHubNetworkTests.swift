import FlownloadCore
import Foundation
import Testing

/// Что приложение на самом деле отправляет в сеть. Вместо GitHub отвечает сервер на этом же компьютере.
@Suite(.timeLimit(.minutes(1)))
struct GitHubNetworkTests {
    @Test("Серверу не видны ни языки из настроек Mac, ни версия системы, ни cookie от прошлых ответов")
    func tellsNothingAboutThePerson() async throws {
        let server = try await LocalServer { request in
            request.hasPrefix("HEAD /release ")
                ? response("200 OK", "Set-Cookie: person=1", "ETag: \"1\"", "Cache-Control: max-age=3600")
                : response("302 Found", "Set-Cookie: person=1", "Location: /release")
        }
        let releases = GitHubReleases.asking(server)

        for _ in 1...2 {
            // Адрес не на GitHub, поэтому ошибка. Зато в ней видно, чем закончилась переадресация.
            let error = await #expect(throws: GitHubReleases.NoRelease.self) {
                try await releases.latest(of: "yt-dlp/yt-dlp")
            }
            #expect(error?.address == server.url.appending(path: "release"))
        }

        #expect(server.requests.all.count == 4)
        for request in server.requests.all {
            #expect(request.hasPrefix("HEAD "))
            #expect(request.contains("\r\nUser-Agent: Flownload\r\n"))
            #expect(request.contains("\r\nAccept-Language: en\r\n"))
            #expect(!request.contains("\r\nCookie:"))
            #expect(!request.contains("\r\nIf-None-Match:"))
        }
    }

    @Test("Время ограничено, даже если сервер молчит или без конца отправляет на другую страницу", arguments: [
        nil, response("302 Found", "Location: /again"),
    ])
    func givesUpInTime(answer: String?) async throws {
        let server = try await LocalServer { _ in
            Thread.sleep(forTimeInterval: 0.3)
            return answer
        }

        let error = await #expect(throws: URLError.self) {
            try await GitHubReleases.asking(server, timeout: 1).latest(of: "yt-dlp/yt-dlp")
        }

        #expect(error?.code == .timedOut)
    }

    @Test("Отмена прекращает проверку сразу")
    func cancellationStopsTheRequest() async throws {
        let server = try await LocalServer { _ in nil }
        let check = AppUpdateCheck(currentVersion: "1.0.0", repository: "flownload/flownload", releases: .asking(server))
        let task = Task { await check.newerRelease() }
        while server.requests.all.isEmpty { try await Task.sleep(for: .milliseconds(20)) }

        let start = ContinuousClock.now
        task.cancel()
        #expect(await task.value == nil)
        while server.abandoned.all.isEmpty { try await Task.sleep(for: .milliseconds(20)) }

        #expect(ContinuousClock.now - start < .seconds(5))
    }
}

/// Ответ сервера без содержимого.
private func response(_ status: String, _ headers: String...) -> String {
    (["HTTP/1.1 \(status)", "Content-Length: 0", "Connection: close"] + headers).joined(separator: "\r\n") + "\r\n\r\n"
}

extension GitHubReleases {
    /// Отправляет настоящие запросы, но вместо GitHub своему серверу.
    fileprivate static func asking(_ server: LocalServer, timeout: TimeInterval? = nil) -> GitHubReleases {
        GitHubReleases { request in
            var request = request
            request.url = server.url
            if let timeout { request.timeoutInterval = timeout }
            return try await GitHubReleases.network(request)
        }
    }
}
