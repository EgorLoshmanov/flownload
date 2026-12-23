import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Запуск ffmpeg: ход, ошибки и отмена. Вместо ffmpeg работают подставные программы.
@Suite(.timeLimit(.minutes(1)))
struct FFmpegTests {
    let folder = try! TemporaryFolder()

    @Test("Общие параметры добавляет сам, остальные передаёт без изменений")
    func addsCommonArguments() async throws {
        let ffmpeg = try makeFFmpeg(#"printf '%s\n' "$@" > "$0.txt""#)
        let command = ["-i", "два слова.mp4", "-map", "0:a:0?", "выход.mp4"]

        try await ffmpeg.run(command, seconds: nil) { _, _ in }

        let list = try String(contentsOf: folder.url.appending(path: "ffmpeg.txt"), encoding: .utf8)
        let arguments = list.split(separator: "\n").map(String.init)
        #expect(arguments.suffix(command.count) == command[...])
        #expect(arguments.contains("-nostdin"))
        #expect(arguments.firstRange(of: ["-progress", "pipe:1"]) != nil)
    }

    @Test("Доля растёт от 0 до 1, даже если ffmpeg пишет странные числа")
    func progressOnlyGrows() async throws {
        let ffmpeg = try makeFFmpeg(reporting: "N/A -21333 2500000 5000000 4000000 N/A 7500000 10000000 12500000")
        let reports = Collected<Double>()

        try await ffmpeg.run([], seconds: 10) { fraction, _ in reports.append(fraction) }

        let fractions = reports.all
        #expect(fractions == fractions.sorted())
        #expect(Set(fractions).isSuperset(of: [0, 0.25, 0.5, 0.75]))
        // Единица означает, что файл готов, поэтому приходит один раз и последней.
        #expect(fractions.last == 1)
        #expect(fractions.dropLast().allSatisfy { 0 <= $0 && $0 < 1 })
    }

    @Test("Если длительность не известна, о ходе не сообщает", arguments: [nil, 0, -1, .nan] as [Double?])
    func staysSilentWithoutDuration(seconds: Double?) async throws {
        let ffmpeg = try makeFFmpeg(reporting: "2500000 5000000")
        let reports = Collected<Double>()

        try await ffmpeg.run([], seconds: seconds) { fraction, _ in reports.append(fraction) }

        #expect(reports.all.isEmpty)
    }

    @Test("Оставшееся время приходит не сразу, а когда скорость уже понятна")
    func tellsTimeLeft() async throws {
        // За десятую долю секунды делается тысячная часть работы, поэтому впереди больше полутора минут.
        let ffmpeg = try makeFFmpeg("for step in {1..45}; do echo out_time_us=${step}000; sleep 0.1; done")
        let reports = Collected<(left: Int?, fraction: Double, time: ContinuousClock.Instant)>()

        try await ffmpeg.run([], seconds: 1) { fraction, left in reports.append((left, fraction, .now)) }

        let working = reports.all.dropLast()
        let (first, last) = (try #require(working.first), try #require(working.last))
        #expect(working.filter { $0.time - first.time < .seconds(2) }.allSatisfy { $0.left == nil })
        let speed = (last.fraction - first.fraction) / ((last.time - first.time) / .seconds(1))
        let expected = (1 - last.fraction) / speed
        #expect(abs(Double(try #require(last.left)) - expected) < expected * 0.2)
        #expect(reports.all.last?.left == 0)
    }

    @Test("Кончилось место на диске")
    func diskFull() async throws {
        // Так заканчивает работу настоящий ffmpeg 9.1. Строка «progress=end» приходит и после ошибки.
        let ffmpeg = try makeFFmpeg("""
            echo out_time_us=5000000
            echo '[out#0/mp4 @ 0x77eb020480] Error writing trailer: No space left on device' >&2
            echo progress=end
            exit 228
            """)
        let reports = Collected<Double>()

        await #expect(throws: Problem.diskFull) {
            try await ffmpeg.run([], seconds: 10) { fraction, _ in reports.append(fraction) }
        }

        #expect(reports.all == [0.5])
    }

    @Test("Если ffmpeg не справился, подробности берутся из его слов", arguments: [
        ("echo 'Invalid data found when processing input' >&2; exit 183", ["183", "Invalid data found"]),
        ("exit 1", ["1"]),
        // Программу остановила сама macOS.
        ("kill -SEGV $$", ["139"]),
        ("kill -KILL $$", ["137"]),
    ])
    func explainsFailure(work: String, expected: [String]) async throws {
        let details = try await failureDetails(of: makeFFmpeg(work))

        for text in expected { #expect(details.contains(text)) }
    }

    @Test("Подробности не разрастаются, а конец сохраняется: там ffmpeg пишет главное")
    func keepsDetailsShort() async throws {
        let details = try await failureDetails(of: makeFFmpeg("""
            for number in {1..3000}; do echo "Error while decoding frame $number"; done >&2
            echo 'Conversion failed!' >&2
            exit 1
            """))

        #expect(details.count < 5000)
        #expect(details.contains("Conversion failed!"))
    }

    @Test func explainsThatProgramIsMissing() async throws {
        let details = try await failureDetails(of: FFmpeg(program: folder.url.appending(path: "нет такой")))

        #expect(details.contains("нет такой"))
    }

    @Test("Отмена — это не ошибка, и ждать её недолго, даже если ffmpeg не слушается", arguments: ["", "trap '' TERM"])
    func cancellation(preparation: String) async throws {
        let ffmpeg = try makeFFmpeg("\(preparation)\necho out_time_us=1000000; while true; do sleep 1; done")
        let reports = Collected<Double>()
        let task = Task { try await ffmpeg.run([], seconds: 10) { fraction, _ in reports.append(fraction) } }
        while reports.all.isEmpty { try await Task.sleep(for: .milliseconds(20)) }

        let start = ContinuousClock.now
        task.cancel()

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(reports.all == [0.1])
    }

    private func makeFFmpeg(_ script: String) throws -> FFmpeg {
        FFmpeg(program: try folder.makeProgram(named: "ffmpeg", script: script))
    }

    /// Подставной ffmpeg, который сообщает, до какого места дошёл. Время в микросекундах.
    private func makeFFmpeg(reporting times: String) throws -> FFmpeg {
        try makeFFmpeg("""
            for time in \(times); do
                printf 'frame=1\\nout_time_us=%s\\nout_time_ms=%s\\nspeed=1x\\nprogress=continue\\n' $time $time
            done
            echo progress=end
            """)
    }

    private func failureDetails(of ffmpeg: FFmpeg) async throws -> String {
        let problem = await #expect(throws: Problem.self) { try await ffmpeg.run([], seconds: 10) { _, _ in } }
        guard case .unexpected(let details) = problem else {
            Issue.record("Ожидалась Problem.unexpected, а пришла \(String(describing: problem))")
            return ""
        }
        return details
    }
}
