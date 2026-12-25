@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Уборка при запуске идёт в фоне, и человек может начать загрузку раньше, чем она закончится.
@Suite(.timeLimit(.minutes(1)))
struct WorkFoldersLaunchTests {
    let temporary = try! TemporaryFolder()

    @Test("Уборка не трогает загрузки, которые начались одновременно с ней, и ничего не забывает")
    func cleaningDuringNewDownloads() async throws {
        let folders = WorkFolders(defaults: UserDefaults(suiteName: temporary.url.appending(path: "settings").path)!)
        let abandoned = try (0..<20).map { _ in try folders.create(near: temporary.url) }
        let cleaning = Task {
            while !Task.isCancelled {
                folders.removeAbandoned()
                await Task.yield()
            }
        }

        let survived = try await withThrowingTaskGroup(of: Bool.self) { group in
            for _ in 0..<4 {
                group.addTask {
                    var survived = true
                    for _ in 0..<100 {
                        try await folders.use(near: temporary.url) { place in
                            for _ in 0..<5 { await Task.yield() }
                            survived = survived && FileManager.default.fileExists(atPath: place.path)
                                && folders.unfinished.contains(place.path)
                        }
                    }
                    return survived
                }
            }
            return try await group.reduce(true) { $0 && $1 }
        }
        cleaning.cancel()
        await cleaning.value

        #expect(survived)
        #expect(!abandoned.contains { FileManager.default.fileExists(atPath: $0.path) })
        #expect(folders.unfinished == [])
    }
}
