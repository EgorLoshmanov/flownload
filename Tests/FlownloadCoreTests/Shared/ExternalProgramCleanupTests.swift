import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признак 4.3: к концу запуска помощников нет даже в списке процессов. Миг, пока macOS их убирает, видно не каждый раз,
/// поэтому запусков здесь много.
@Suite(.timeLimit(.minutes(1)))
struct ExternalProgramCleanupTests {
    let folder = try! TemporaryFolder()

    @Test("После обычного завершения помощников нет ни разу из тридцати")
    func helpersAreGoneAfterEveryRun() async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: Self.eightHelpers))
        var left: [pid_t] = []

        for _ in 1...30 {
            let outcome = try await program.run([])
            let helpers = outcome.output.split(separator: "\n").compactMap { pid_t($0) }
            #expect(helpers.count == 8)
            left += helpers.filter { kill($0, 0) == 0 }
        }

        #expect(left == [])
    }

    @Test("После отмены помощников нет ни разу из пятидесяти")
    func helpersAreGoneAfterEveryCancellation() async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: Self.eightHelpers + "; wait"))
        var left: [pid_t] = []

        for _ in 1...50 {
            let lines = Collected<ExternalProgram.Line>()
            let task = Task { try await program.run([]) { lines.append($0) } }
            while lines.all.count < 8 { try await Task.sleep(for: .milliseconds(2)) }
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
            let helpers = lines.all.compactMap { if case .output(let text) = $0 { pid_t(text) } else { nil } }
            left += helpers.filter { kill($0, 0) == 0 }
        }

        #expect(left == [])
    }

    /// Помощники ничего не печатают, поэтому вывод заканчивается раньше, чем они.
    private static let eightHelpers = "for i in 1 2 3 4 5 6 7 8; do sleep 60 >/dev/null 2>&1 & echo $!; done"
}
