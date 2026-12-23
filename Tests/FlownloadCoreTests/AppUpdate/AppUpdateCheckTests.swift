import FlownloadCore
import Foundation
import Testing

/// Признаки 9.1 и 9.2: приложение сообщает о новой версии и молчит во всех остальных случаях.
struct AppUpdateCheckTests {
    /// Приложение версии 1.9.0, которое спрашивает подставной GitHub.
    private func check(_ releases: GitHubReleases) -> AppUpdateCheck {
        AppUpdateCheck(currentVersion: "1.9.0", repository: "flownload/flownload", releases: releases)
    }

    @Test("9.1. О новой версии сообщает вместе со ссылкой на её страницу", arguments: ["1.10.0", "v1.10.0"])
    func tellsAboutNewerVersion(tag: String) async {
        let page = "https://github.com/flownload/flownload/releases/tag/\(tag)"

        let release = await check(.fake(address: page)).newerRelease()

        #expect(release == AppRelease(version: "1.10.0", page: URL(string: page)!))
    }

    @Test("9.2. Молчит, если на GitHub та же версия, более старая или тестовая", arguments: [
        "1.9.0", "v1.9.0", "1.9", "1.8.12", "1.10.0-beta", "nightly",
    ])
    func staysSilentWhenNothingIsNewer(tag: String) async {
        let page = "https://github.com/flownload/flownload/releases/tag/\(tag)"

        #expect(await check(.fake(address: page)).newerRelease() == nil)
    }

    @Test("9.2. Молчит, если нет интернета", arguments: [
        URLError.Code.notConnectedToInternet, .timedOut, .cannotFindHost, .secureConnectionFailed,
    ])
    func staysSilentWithoutInternet(code: URLError.Code) async {
        #expect(await check(.fake(error: URLError(code))).newerRelease() == nil)
    }

    @Test("Молчит, если ответ странный", arguments: [
        ("https://github.com/flownload/flownload/releases", 200),
        ("https://github.com/flownload/flownload/releases/latest", 404),
        ("https://github.com/flownload/flownload/releases/tag/2.0.0", 503),
        ("https://example.com/flownload/flownload/releases/tag/2.0.0", 200),
    ])
    func staysSilentWhenTheAnswerIsStrange(address: String, status: Int) async {
        #expect(await check(.fake(address: address, status: status)).newerRelease() == nil)
    }

    @Test("Пока приложение не опубликовано, никого не спрашивает")
    func asksNobodyBeforePublication() async {
        let requests = Collected<URLRequest>()
        let releases = GitHubReleases.fake(
            address: "https://github.com/flownload/flownload/releases/tag/2.0.0", requests: requests
        )

        let check = AppUpdateCheck(currentVersion: "1.9.0", repository: nil, releases: releases)

        #expect(await check.newerRelease() == nil)
        #expect(requests.all.isEmpty)
    }

    @Test("Молчит, если собственная версия неизвестна: сравнивать не с чем")
    func staysSilentWithoutOwnVersion() async {
        let releases = GitHubReleases.fake(address: "https://github.com/flownload/flownload/releases/tag/2.0.0")

        let check = AppUpdateCheck(currentVersion: "", repository: "flownload/flownload", releases: releases)

        #expect(await check.newerRelease() == nil)
    }
}
