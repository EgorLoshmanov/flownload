import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Запуск yt-dlp и ffmpeg. Признак 4.3: после отмены в фоне ничего не остаётся.
@Suite(.timeLimit(.minutes(1)))
struct ExternalProgramTests {
    let folder = try! TemporaryFolder()

    @Test func returnsOutputErrorsAndExitCode() async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: "echo привет; echo беда >&2; exit 3"))

        let outcome = try await program.run([])

        #expect(outcome.output == "привет\n")
        #expect(outcome.errors == "беда\n")
        #expect(outcome.exitCode == 3)
        #expect(!outcome.succeeded)
    }

    @Test func passesArgumentsUnchanged() async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: #"printf '[%s]' "$@""#))
        let arguments = ["два слова", "кавычки \" и '", "$HOME", "-начинается с дефиса", "😀", ""]

        let outcome = try await program.run(arguments)

        #expect(outcome.output == arguments.map { "[\($0)]" }.joined())
    }

    @Test("Строки приходят по мере появления, в том числе разделённые возвратом каретки")
    func reportsLinesWhileRunning() async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: #"printf 'раз\nдва\rтри'; printf 'ошибка\n' >&2"#))
        let lines = Collected<ExternalProgram.Line>()

        _ = try await program.run([]) { lines.append($0) }

        #expect(lines.all.filter { $0 != .error("ошибка") } == [.output("раз"), .output("два"), .output("три")])
        #expect(lines.all.contains(.error("ошибка")))
    }

    @Test("Длинный вывод в оба потока не останавливает программу")
    func survivesLargeOutput() async throws {
        let script = "head -c 3000000 /dev/zero | tr '\\0' 'a'; head -c 3000000 /dev/zero | tr '\\0' 'b' >&2"
        let program = ExternalProgram(url: try folder.makeProgram(script: script))

        let outcome = try await program.run([])

        #expect(outcome.output.utf8.count == 3_000_000)
        #expect(outcome.errors.utf8.count == 3_000_000)
    }

    @Test("Программе не видны Homebrew и другие чужие программы")
    func hidesForeignPrograms() async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: "echo $PATH"))

        let outcome = try await program.run([])

        #expect(outcome.output == "/usr/bin:/bin:/usr/sbin:/sbin\n")
    }

    @Test func reportsMissingProgram() async {
        let program = ExternalProgram(url: folder.url.appending(path: "нет такой"))

        await #expect(throws: ExternalProgram.LaunchFailure.self) { try await program.run([]) }
    }

    @Test("Отмена останавливает программу и всё, что она запустила, быстрее чем за 5 секунд")
    func cancellationStopsTheWholeFamily() async throws {
        let script = "sleep 60 & echo $!; echo $$; wait"
        try await checkCancellation(script: script, processes: 2)
    }

    @Test("Отмена действует и на программу, которая не хочет завершаться")
    func cancellationStopsStubbornPrograms() async throws {
        let stubborn = "trap '' TERM; echo $$; while true; do sleep 1; done"
        let script = "bash -c \"\(stubborn.replacingOccurrences(of: "$", with: "\\$"))\" & \(stubborn)"
        try await checkCancellation(script: script, processes: 2)
    }

    @Test("Если программа завершилась, а её помощник остался, помощник тоже завершается")
    func leavesNoHelpersBehind() async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: "sleep 60 & echo $!"))

        let outcome = try await program.run([])

        let helper = try #require(pid_t(outcome.output.trimmingCharacters(in: .newlines)))
        #expect(!isRunning(helper))
    }

    @Test func doesNotStartWhenAlreadyCancelled() async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: "touch \"$1\""))
        let trace = folder.url.appending(path: "след")

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await program.run([trace.path])
        }

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!FileManager.default.fileExists(atPath: trace.path))
    }

    /// Запускает сценарий, который печатает номера своих процессов, отменяет его и проверяет, что все они завершились.
    private func checkCancellation(script: String, processes: Int) async throws {
        let program = ExternalProgram(url: try folder.makeProgram(script: script))
        let lines = Collected<ExternalProgram.Line>()
        let task = Task { try await program.run([]) { lines.append($0) } }
        while lines.all.count < processes { try await Task.sleep(for: .milliseconds(20)) }
        let numbers = lines.all.compactMap { if case .output(let text) = $0 { pid_t(text) } else { nil } }
        #expect(numbers.count == processes)

        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(numbers.filter(isRunning) == [])
    }

    private func isRunning(_ number: pid_t) -> Bool {
        kill(number, 0) == 0
    }
}

/// Собирает значения, которые приходят из другого потока.
final class Collected<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Value] = []

    func append(_ value: Value) { lock.withLock { values.append(value) } }
    var all: [Value] { lock.withLock { values } }
}
