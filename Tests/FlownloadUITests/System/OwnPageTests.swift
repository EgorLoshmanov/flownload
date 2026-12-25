import FlownloadCore
@testable import FlownloadUI
import Foundation
import TestSupport
import Testing

struct OwnPageTests {
    @Test("9.1. О новой версии приложение спрашивает на своей странице: её адрес записан в Info.plist")
    func asksOnItsOwnPage() async throws {
        // То же приложение, только старой версии.
        let temporary = try TemporaryFolder()
        let contents = temporary.url.appending(path: "Flownload.app/Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = try String(contentsOf: ProjectPaths.root.appending(path: "scripts/Info.plist"), encoding: .utf8)
        try info.replacing("__VERSION__", with: "0.9.0")
            .write(to: contents.appending(path: "Info.plist"), atomically: true, encoding: .utf8)
        let app = try #require(Bundle(url: temporary.url.appending(path: "Flownload.app")))
        let project = "https://github.com/EgorLoshmanov/flownload"
        let page = try #require(URL(string: "\(project)/releases/tag/v1.0.0"))
        let gitHub = GitHubReleases { request in
            #expect(request.url?.absoluteString == "\(project)/releases/latest")
            return (Data(), HTTPURLResponse(url: page, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let release = await ScreenServices.updateCheck(of: app, releases: gitHub).newerRelease()

        #expect(release == AppRelease(version: "1.0.0", page: page))
    }
}
