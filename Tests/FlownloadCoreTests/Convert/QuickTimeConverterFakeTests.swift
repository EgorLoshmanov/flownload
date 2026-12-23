import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Преобразование с подставным ffmpeg: случаи, которые с настоящим не повторить или долго ждать.
@Suite(.timeLimit(.minutes(1)))
struct QuickTimeConverterFakeTests {
    let folder = try! TemporaryFolder()
    var source: URL { folder.url.appending(path: "source.mp4") }
    var destination: URL { folder.url.appending(path: "result.mp4") }

    @Test("6.5. Отменить можно на любом этапе, недописанного файла не остаётся", arguments: [
        // ffmpeg ещё читает сведения о файле.
        ("echo $$ > pid; sleep 60", "exit 1"),
        // Преобразование в разгаре.
        (report(), "echo начало > \"$out\"; echo $$ > pid; sleep 60"),
        // Последний шаг: ffmpeg переписывает готовый файл и на просьбу закончить не отвечает.
        (report(), "trap '' TERM; echo всё > \"$out\"; echo out_time_us=10000000; echo $$ > pid; while true; do sleep 1; done"),
    ])
    func cancellation(details: String, work: String) async throws {
        let converter = try makeConverter(details: details, work: work)
        let pid = folder.url.appending(path: "pid")
        let task = Task { try await converter.convert(source, to: destination) { _ in } }
        var program: pid_t?
        while program == nil {
            try await Task.sleep(for: .milliseconds(20))
            program = try? pid_t(String(contentsOf: pid, encoding: .utf8).trimmingCharacters(in: .newlines))
        }

        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(!FileManager.default.fileExists(atPath: destination.path))
        #expect(kill(try #require(program), 0) == -1)
    }

    @Test("Если отменили ещё до начала, ffmpeg не запускается")
    func alreadyCancelled() async throws {
        let converter = try makeConverter(details: "touch след", work: "touch след")
        let before = try folder.contents()

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await converter.convert(source, to: destination) { _ in }
        }

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try folder.contents() == before)
    }

    @Test("Если ffmpeg не справился, недописанного файла не остаётся", arguments: [
        ("echo начало > \"$out\"; exit 228", true),
        ("echo начало > \"$out\"; exit 1", false),
    ])
    func failure(work: String, isDiskFull: Bool) async throws {
        let converter = try makeConverter(details: Self.report(), work: work)

        let problem = await #expect(throws: Problem.self) {
            try await converter.convert(source, to: destination) { _ in }
        }

        #expect((problem == .diskFull) == isDiskFull)
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test("Файл, который уже лежит на этом месте, не меняется и не пропадает")
    func keepsExistingFile() async throws {
        let converter = try makeConverter(details: Self.report(), work: "echo новое > \"$out\"")
        try Data("старое".utf8).write(to: destination)
        try Data("исходное".utf8).write(to: source)

        for place in [destination, source] {
            let problem = await #expect(throws: Problem.self) {
                try await converter.convert(source, to: place) { _ in }
            }
            // Из ошибки понятно, какой файл помешал.
            #expect("\(String(describing: problem))".contains(place.lastPathComponent))
        }

        #expect(try Data(contentsOf: destination) == Data("старое".utf8))
        #expect(try Data(contentsOf: source) == Data("исходное".utf8))
    }

    @Test("Длительность берётся из сведений о файле, а не из его названия", arguments: [
        ("00:00:10.00", 5.0),
        ("01:10:28.70", 2114.35),
        ("100:00:00.00", 180_000),
    ])
    func readsDuration(duration: String, half: Double) async throws {
        let work = "echo out_time_us=\(Int(half * 1_000_000)); echo готово > \"$out\""
        let converter = try makeConverter(details: Self.report(duration: duration), work: work)
        let reports = Collected<DownloadProgress>()

        try await converter.convert(source, to: destination) { reports.append($0) }

        #expect(reports.all.map(\.fraction) == [0, 0.5, 1])
    }

    @Test("Если длительность не известна, видны только начало и конец")
    func unknownDuration() async throws {
        let work = "echo out_time_us=5000000; echo готово > \"$out\""
        let converter = try makeConverter(details: Self.report(duration: "N/A"), work: work)
        let reports = Collected<DownloadProgress>()

        try await converter.convert(source, to: destination) { reports.append($0) }

        #expect(reports.all.map(\.fraction) == [0, 1])
        #expect(FileManager.default.fileExists(atPath: destination.path))
    }

    /// Что настоящий ffmpeg 9.1 рассказывает о файле. В названии ролика стоит то, что легко принять за сведения о нём.
    private static func report(duration: String = "00:00:10.00") -> String {
        """
        cat >&2 <<'REPORT'
        Input #0, mov,mp4,m4a,3gp,3g2,mj2, from '/source.mp4':
          Metadata:
            title           : Duration: 00:00:01.00, start: 0.000000
                            :   Duration: 00:00:02.00, start: 0.000000
            encoder         : Lavf62.12.101
          Duration: \(duration), start: 0.000000, bitrate: 13441 kb/s
          Stream #0:0[0x1](eng): Video: vp9 (Profile 0) (vp09 / 0x39307076), yuv420p(tv, bt709), 3840x2160, 30 fps (default)
          Stream #0:1[0x2](und): Audio: aac (LC) (mp4a / 0x6134706D), 44100 Hz, stereo, fltp, 128 kb/s (default)
        At least one output file must be specified
        REPORT
        exit 1
        """
    }

    /// - Parameters:
    ///   - details: что делает подставной ffmpeg, когда его спрашивают о файле
    ///   - work: что он делает вместо преобразования. `$out` — файл, который он должен записать.
    private func makeConverter(details: String, work: String) throws -> QuickTimeConverter {
        let script = """
            cd "$(dirname "$0")"
            out="${@: -1}"
            if [[ "$out" == */source.mp4 ]]; then
            \(details)
            else
            \(work)
            fi
            """
        return QuickTimeConverter(ffmpeg: FFmpeg(program: try folder.makeProgram(named: "ffmpeg", script: script)))
    }
}
