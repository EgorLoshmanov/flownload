import AVFoundation
@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Загрузка с настоящего YouTube. Запуск: FLOWNLOAD_ONLINE=1 scripts/test.sh --filter DownloadOnline
/// Перед каждым обращением к YouTube пауза. За один раз скачивается около 60 МБ.
@Suite(.online, .needsDownloadPrograms, .serialized, .timeLimit(.minutes(3)))
struct DownloadOnlineTests {
    /// Что скачать и что должно получиться.
    struct Example: Sendable, CustomTestStringConvertible {
        let video: SampleVideo
        var quality: String?
        var sound = SoundChoice.withSound
        var converts = false
        /// Например, «h264 1920x1080 30». Пусто, если картинки быть не должно.
        var picture: String?

        var testDescription: String { "\(video.id) \(quality ?? "") \(sound)\(converts ? " для QuickTime" : "")" }
    }

    static let examples = [
        Example(video: .fourK, quality: "1080p", picture: "h264 1920x1080 25"),
        Example(video: .fourK, quality: "2160p", picture: "av1 3840x2160 25"),
        Example(video: .fourK, quality: "2160p", converts: true, picture: "hevc 3840x2160 25"),
        Example(video: .shorts, quality: "1080p", picture: "h264 1080x1920 30"),
        Example(video: .fast, quality: "1080p60", picture: "h264 1920x1080 60"),
        Example(video: .old, quality: "480p", sound: .withoutSound, picture: "h264 640x480 30"),
        Example(video: .dubbed, quality: "144p", picture: "h264 256x144 25"),
        Example(video: .dubbed, sound: .soundOnly),
    ]

    let temporary = try! TemporaryFolder()

    @Test("3.1–3.4, 4.1, 4.2, 6.1, 6.3. В файле то, что выбрано, и он открывается", arguments: examples)
    func download(example: Example) async throws {
        let programs = try RealPrograms(in: temporary)
        let downloader = makeDownloader(programs)
        try await pause()
        let video = try await downloader.details(for: example.video.link)
        let quality = video.qualities.first { $0.label == example.quality }
        let reports = Collected<DownloadProgress>()

        let file = try await downloader.download(DownloadRequest(
            video: video, quality: quality, sound: example.sound, convertForQuickTime: example.converts, folder: folder()
        )) { reports.append($0) }

        #expect(file.lastPathComponent == FileName.make(
            title: example.video.title, videoID: example.video.id, quality: example.quality,
            fileExtension: example.picture == nil ? "m4a" : "mp4"
        ))
        let probe = try await Probe(file)
        #expect(probe.picture == example.picture)
        #expect(probe.sound == (example.sound == .withoutSound ? nil : "aac"))
        // Все ролики сняты на английском. У роликов с озвучками остальные дорожки помечены своими языками.
        #expect(probe.language == (example.sound == .withoutSound ? nil : "eng"))
        // Картинка и звук начинаются одновременно и одинаково длятся.
        #expect(probe.starts.allSatisfy { abs($0) < 0.05 })
        #expect(probe.lengths.allSatisfy { abs($0 - Double(example.video.seconds)) < 1.5 })

        if quality?.opensInQuickTime != false || example.converts {
            #expect(try await opensInQuickTime(file, frames: probe.frames))
        }
        if !example.converts {
            let shown = try #require(video.bytes(quality: quality, sound: example.sound))
            #expect(abs(Double(try size(of: file)) / Double(shown) - 1) < 0.2)
        }
        for stage in [DownloadProgress.Stage.downloading, .converting] {
            let fractions = reports.all.filter { $0.stage == stage }.map(\.fraction)
            #expect(fractions == fractions.sorted())
            #expect(fractions.isEmpty ? stage == .converting && !example.converts : fractions.first == 0 && fractions.last == 1)
        }
        try await expectNothingLeft(programs, saved: [file.lastPathComponent])
    }

    @Test("4.3. Отмена в начале и в середине настоящей загрузки", arguments: [0.0, 0.2])
    func cancellation(fraction: Double) async throws {
        let programs = try RealPrograms(in: temporary)
        let downloader = makeDownloader(programs)
        try await pause()
        let video = try await downloader.details(for: SampleVideo.all[0].link)
        let request = try DownloadRequest(
            video: video, quality: video.qualities.last, sound: .withSound, convertForQuickTime: false, folder: folder()
        )
        let reports = Collected<DownloadProgress>()
        let task = Task { try await downloader.download(request) { reports.append($0) } }
        try await wait { reports.all.contains { $0.fraction >= fraction } }

        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(ContinuousClock.now - start < .seconds(5))
        try await expectNothingLeft(programs, saved: [])
    }

    @Test("Если ссылки устарели, YouTube отвечает отказом, и приложение берёт новые")
    func oldLinks() async throws {
        // В первом ответе срок у ссылок истёк в 1970 году.
        let launcher = try temporary.makeProgram(named: "launcher", script: """
            [[ " $* " == *" -J "* ]] || exec "$@"
            echo вопрос >> '\(temporary.url.path)/questions'
            sleep 2.5
            if [ $(($(wc -l < '\(temporary.url.path)/questions'))) = 1 ]; then
                "$@" | sed -E 's/([?&]expire=)[0-9]+/\\11/g'
            else
                "$@"
            fi
            """)
        let programs = try RealPrograms(in: temporary, launcher: "'\(launcher.path)'")
        let downloader = makeDownloader(programs)
        let video = try await downloader.details(for: SampleVideo.fourK.link)

        let file = try await downloader.download(DownloadRequest(
            video: video, quality: video.qualities.first, sound: .withSound, convertForQuickTime: false, folder: folder()
        )) { _ in }

        #expect(try temporary.lines(of: "questions").count == 2)
        #expect(try await Probe(file).picture == "h264 256x144 25")
        try await expectNothingLeft(programs, saved: [file.lastPathComponent])
    }

    // MARK: Помощники

    private func makeDownloader(_ programs: RealPrograms) -> VideoDownloader {
        VideoDownloader(
            ytDlp: programs.ytDlp, ffmpeg: FFmpeg(program: ProjectPaths.helpers.appending(path: "ffmpeg")), workFolders: workFolders
        )
    }

    private var workFolders: WorkFolders {
        WorkFolders(defaults: UserDefaults(suiteName: temporary.url.appending(path: "settings").path)!)
    }

    private func folder() throws -> URL {
        let folder = temporary.url.appending(path: "Видео")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func expectNothingLeft(_ programs: RealPrograms, saved: [String]) async throws {
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder().path).map(\.precomposedStringWithCanonicalMapping)
            == saved.map(\.precomposedStringWithCanonicalMapping))
        #expect(workFolders.unfinished == [])
        #expect(try await stops(programs.running))
        #expect(try programs.traces() == [])
    }

    private func pause() async throws {
        try await Task.sleep(for: .seconds(2.5))
    }

    private func size(of file: URL) throws -> Int {
        try #require(file.resourceValues(forKeys: [.fileSizeKey]).fileSize)
    }

    /// Читает файл до последнего кадра через AVFoundation, на которой работает QuickTime.
    private func opensInQuickTime(_ file: URL, frames: Int) async throws -> Bool {
        let asset = AVURLAsset(url: file)
        guard try await asset.load(.isPlayable) else { return false }
        for (type, settings) in [
            (AVMediaType.video, [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange]),
            (.audio, [AVFormatIDKey: kAudioFormatLinearPCM]),
        ] {
            for track in try await asset.loadTracks(withMediaType: type) {
                let reader = try AVAssetReader(asset: asset)
                let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
                reader.add(output)
                reader.startReading()
                var count = 0
                while let sample = output.copyNextSampleBuffer() { count += sample.numSamples }
                guard reader.status == .completed, count > 0, type == .audio || count == frames else { return false }
            }
        }
        return true
    }
}

/// Что ffprobe рассказал о файле.
private struct Probe {
    var picture: String?
    var sound: String?
    var language: String?
    var frames = 0
    var starts: [Double] = []
    var lengths: [Double] = []

    init(_ file: URL) async throws {
        let ffprobe = ExternalProgram(url: ProjectPaths.helpers.appending(path: "ffprobe"))
        let outcome = try await ffprobe.run([
            "-v", "error", "-count_packets", "-show_streams", "-show_format", "-of", "json", file.path,
        ])
        let answer = try #require(JSONSerialization.jsonObject(with: Data(outcome.output.utf8)) as? [String: Any])
        for stream in answer["streams"] as? [[String: Any]] ?? [] {
            let codec = stream["codec_name"] as? String ?? "?"
            if stream["codec_type"] as? String == "video" {
                let rate = (stream["avg_frame_rate"] as? String ?? "").split(separator: "/").compactMap { Double($0) }
                let frames = rate.count == 2 ? Int((rate[0] / rate[1]).rounded()) : 0
                picture = "\(codec) \(stream["width"] ?? "?")x\(stream["height"] ?? "?") \(frames)"
                self.frames = Int(stream["nb_read_packets"] as? String ?? "") ?? 0
            } else {
                sound = codec
                language = (stream["tags"] as? [String: Any])?["language"] as? String
            }
            starts.append(Double(stream["start_time"] as? String ?? "") ?? .infinity)
            lengths.append(Double(stream["duration"] as? String ?? "") ?? .infinity)
        }
    }
}

private extension SampleVideo {
    static let fourK = all[1]
    static let old = all[4]
    static let fast = all[6]
}
