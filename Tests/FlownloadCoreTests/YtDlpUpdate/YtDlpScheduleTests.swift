@testable import FlownloadCore
import Foundation
import Testing

/// Признак 8.1: приложение само вспоминает, что пора обновить yt-dlp.
@Suite(.timeLimit(.minutes(1)))
struct YtDlpScheduleTests {
    /// Что делало расписание, по порядку.
    enum Step: Equatable {
        case update
        case sleep(Duration)
    }

    @Test("8.1, 8.3. Проверка идёт при запуске и раз в сутки, а после неудачи — через час")
    func repeatsForever() async {
        let steps = Collected<Step>()
        let results: [YtDlpUpdateResult] = [.failed(reason: "нет интернета"), .installed(version: "2026.12.12"), .upToDate]
        var schedule = YtDlpSchedule {
            steps.append(.update)
            return results[steps.all.count { $0 == .update } - 1]
        }
        schedule.sleep = {
            steps.append(.sleep($0))
            if steps.all.count == results.count * 2 { throw CancellationError() }
        }

        await schedule.run()

        #expect(steps.all == [
            .update, .sleep(.seconds(3600)), .update, .sleep(.seconds(86_400)), .update, .sleep(.seconds(86_400)),
        ])
    }

    @Test("4.3. Когда приложение закрывается, расписание останавливается сразу, даже посреди обновления", arguments: [false, true])
    func stopsWithTheApp(whileUpdating: Bool) async throws {
        let updates = Collected<Bool>()
        let schedule = YtDlpSchedule {
            updates.append(true)
            if whileUpdating { try? await Task.sleep(for: .seconds(600)) }
            return .failed(reason: "остановлено")
        }
        let work = Task { await schedule.run() }
        try await wait { !updates.all.isEmpty }

        let start = ContinuousClock.now
        work.cancel()
        await work.value

        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(updates.all.count == 1)
    }
}
