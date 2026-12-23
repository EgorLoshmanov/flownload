import FlownloadCore
import Foundation
import Testing

/// Последний выпуск на GitHub. Ответы GitHub здесь подставные.
struct GitHubReleasesTests {
    @Test(arguments: [
        ("https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12", "2026.12.12"),
        ("https://github.com/yt-dlp/yt-dlp/releases/tag/v1.2.0", "1.2.0"),
        ("https://github.com/new-owner/New.name_2/releases/tag/1.2.0", "1.2.0"),
    ])
    func findsVersionAndPage(address: String, version: String) async throws {
        let release = try await GitHubReleases.fake(address: address).latest(of: "yt-dlp/yt-dlp")

        #expect(release == AppRelease(version: version, page: URL(string: address)!))
    }

    @Test("Спрашивает один раз и не рассказывает о человеке")
    func asksOnceAndAnonymously() async throws {
        let requests = Collected<URLRequest>()
        let releases = GitHubReleases.fake(
            address: "https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.12", requests: requests
        )

        _ = try await releases.latest(of: "yt-dlp/yt-dlp")

        let request = try #require(requests.all.first)
        #expect(requests.all.count == 1)
        #expect(request.httpMethod == "HEAD")
        #expect(request.url?.absoluteString == "https://github.com/yt-dlp/yt-dlp/releases/latest")
        #expect(request.allHTTPHeaderFields == ["User-Agent": "Flownload"])
        #expect(!request.httpShouldHandleCookies)
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
        #expect(request.timeoutInterval == 15)
    }

    @Test("Любой итоговый адрес, кроме страницы выпуска на GitHub, — ошибка", arguments: [
        // У проекта нет выпусков, переадресации не было, GitHub просит войти.
        "https://github.com/yt-dlp/yt-dlp/releases",
        "https://github.com/yt-dlp/yt-dlp/releases/latest",
        "https://github.com/login?return_to=https://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0",
        // Другой сайт или небезопасное соединение.
        "https://example.com/yt-dlp/yt-dlp/releases/tag/1.2.0",
        "https://example.com/https://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0",
        "https://github.com.example.com/yt-dlp/yt-dlp/releases/tag/1.2.0",
        "https://github.com@example.com/yt-dlp/yt-dlp/releases/tag/1.2.0",
        "https://githubXcom/yt-dlp/yt-dlp/releases/tag/1.2.0",
        "https://gist.github.com/yt-dlp/yt-dlp/releases/tag/1.2.0",
        "https://someone@github.com/yt-dlp/yt-dlp/releases/tag/1.2.0",
        "https://github.com:8443/yt-dlp/yt-dlp/releases/tag/1.2.0",
        "http://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0",
        // Другая страница GitHub.
        "https://github.com/yt-dlp/releases/tag/1.2.0",
        "https://github.com/yt-dlp/yt-dlp/releases/download/1.2.0/yt-dlp_macos",
        "https://github.com/yt-dlp/yt-dlp/releases/tag/",
        "https://github.com/yt-dlp/yt-dlp/releases/tag/..",
        "https://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0/../../../../../someone/else",
        "https://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0%2F..%2F..",
        "https://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0?next=https://example.com",
        "https://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0#files",
        // Вместо номера версии что-то другое.
        "https://github.com/yt-dlp/yt-dlp/releases/tag/nightly",
        "https://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0-beta",
    ])
    func anyOtherAddressIsAnError(address: String) async {
        await #expect(throws: GitHubReleases.NoRelease.self) {
            try await GitHubReleases.fake(address: address).latest(of: "yt-dlp/yt-dlp")
        }
    }

    @Test("Если страница выпуска не открывается, это ошибка", arguments: [404, 429, 503])
    func brokenPageIsAnError(status: Int) async {
        let address = "https://github.com/yt-dlp/yt-dlp/releases/tag/1.2.0"

        let error = await #expect(throws: GitHubReleases.NoRelease.self) {
            try await GitHubReleases.fake(address: address, status: status).latest(of: "yt-dlp/yt-dlp")
        }

        #expect(error?.status == status)
        #expect(error?.address?.absoluteString == address)
    }

    @Test func networkErrorIsPassedOn() async {
        await #expect(throws: URLError(.notConnectedToInternet)) {
            try await GitHubReleases.fake(error: URLError(.notConnectedToInternet)).latest(of: "yt-dlp/yt-dlp")
        }
    }
}

extension GitHubReleases {
    /// Подставной GitHub: на любой запрос отвечает так, будто переадресация закончилась на этом адресе.
    static func fake(
        address: String, status: Int = 200, requests: Collected<URLRequest> = Collected()
    ) -> GitHubReleases {
        GitHubReleases { request in
            requests.append(request)
            let url = URL(string: address)!
            return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    /// Подставной GitHub, от которого ответа не добиться.
    static func fake(error: any Error) -> GitHubReleases {
        GitHubReleases { _ in throw error }
    }
}
