import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признаки 6.4, 6.5 и 7.4: настоящий ffmpeg преобразует пробные ролики 4K.
@Suite(.serialized, .needs("ffmpeg"), .timeLimit(.minutes(2)))
struct QuickTimeConverterTests {
    let folder = try! TemporaryFolder()
    let ffmpeg = FFmpeg(program: ProjectPaths.helpers.appending(path: "ffmpeg"))
    var converter: QuickTimeConverter { QuickTimeConverter(ffmpeg: ffmpeg) }
    var destination: URL { folder.url.appending(path: "готово.mp4") }

    @Test("6.4. Файл открывается в QuickTime, всё в нём как было", arguments: SampleClip.all)
    func opensInQuickTime(clip: SampleClip) async throws {
        let source = try Data(contentsOf: clip.url)

        try await converter.convert(clip.url, to: destination) { _ in }

        let file = try await PlayedFile(destination)
        #expect(file.isPlayable)
        #expect(file.videoCodec == "hvc1")
        #expect(file.width == clip.width)
        #expect(file.height == clip.height)
        #expect(file.isHDR == clip.isHDR)
        // Каждый кадр на своём месте, поэтому и частота прежняя.
        #expect(file.frames.map(\.number) == clip.frames)
        #expect(file.frames.allSatisfy { abs($0.time - Double($0.number) / clip.rate) < 0.001 })

        #expect(file.audioCodec == (clip.hasSound ? "aac" : nil))
        if clip.hasSound {
            #expect(abs(file.soundSeconds - 2) < 0.05)
            #expect(file.flashes.count == 5)
            #expect(file.beeps.count == 5)
            #expect(zip(file.flashes, file.beeps).allSatisfy { abs($0 - $1) <= 0.04 })
        }
        #expect(try Data(contentsOf: clip.url) == source)
    }

    @Test("Звук AAC не перекодируется", arguments: [SampleClip.vp9, .hdr])
    func keepsSoundUntouched(clip: SampleClip) async throws {
        try await converter.convert(clip.url, to: destination) { _ in }

        let sound = try await PlayedFile.compressedSound(of: destination)
        #expect(!sound.isEmpty)
        #expect(try await sound == PlayedFile.compressedSound(of: clip.url))
    }

    @Test("6.5. Виден ход: доля растёт от 0 до 1")
    func reportsProgress() async throws {
        let reports = Collected<DownloadProgress>()

        try await converter.convert(SampleClip.av1.url, to: destination) { reports.append($0) }

        let fractions = reports.all.map(\.fraction)
        #expect(reports.all.allSatisfy { $0.stage == .converting })
        #expect(fractions.first == 0)
        #expect(fractions.last == 1)
        #expect(fractions == fractions.sorted())
        #expect(fractions.contains { 0 < $0 && $0 < 1 })
    }

    @Test("6.5. После отмены не остаётся ни файла, ни работающего ffmpeg")
    func cancellationLeavesNothing() async throws {
        let long = folder.url.appending(path: "длинный.mp4")
        let again = ["-stream_loop", "30", "-i", SampleClip.av1.url.path, "-c", "copy", long.path]
        try await ffmpeg.run(again, seconds: nil) { _, _ in }
        let reports = Collected<DownloadProgress>()
        let task = Task { try await converter.convert(long, to: destination) { reports.append($0) } }
        while (reports.all.last?.fraction ?? 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(try folder.contents().count == 2)

        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(try folder.contents() == ["длинный.mp4"])
        let search = ExternalProgram(url: URL(filePath: "/usr/bin/pgrep"))
        #expect(try await search.run(["-f", folder.url.lastPathComponent]).output == "")
    }

    @Test("7.4. Если место на диске кончилось, об этом сказано прямо, а недописанный файл убран")
    func diskFull() async throws {
        try await withSmallDisk { disk in
            let unfinished = disk.appending(path: "готово.mp4")

            await #expect(throws: Problem.diskFull) {
                try await converter.convert(SampleClip.av1.url, to: unfinished) { _ in }
            }

            #expect(!FileManager.default.fileExists(atPath: unfinished.path))
        }
    }

    @Test("Испорченный ролик — это ошибка, и файла после неё не остаётся")
    func brokenSource() async throws {
        let source = folder.url.appending(path: "испорчен.mp4")
        try Data("это не видео".utf8).write(to: source)

        let problem = await #expect(throws: Problem.self) {
            try await converter.convert(source, to: destination) { _ in }
        }

        guard case .unexpected(let details) = problem else {
            Issue.record("Ожидалась Problem.unexpected, а пришла \(String(describing: problem))")
            return
        }
        #expect(details.contains("Invalid data found"))
        #expect(try folder.contents() == ["испорчен.mp4"])
    }

    /// Подключает образ диска, на котором осталось 40 КБ, и отключает его после проверки.
    private func withSmallDisk(_ body: (URL) async throws -> Void) async throws {
        let image = folder.url.appending(path: "диск.dmg")
        let disk = folder.url.appending(path: "диск")
        let hdiutil = ExternalProgram(url: URL(filePath: "/usr/bin/hdiutil"))
        let created = try await hdiutil.run(["create", "-size", "2m", "-fs", "HFS+", "-layout", "NONE", image.path])
        try #require(created.succeeded, "\(created.errors)")
        let attached = try await hdiutil.run(["attach", "-nobrowse", "-mountpoint", disk.path, image.path])
        try #require(attached.succeeded, "\(attached.errors)")

        var failure: (any Error)?
        do {
            let free = try disk.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0
            try Data(count: free - 40_000).write(to: disk.appending(path: "занято"))
            try await body(disk)
        } catch {
            failure = error
        }
        // Отдельная задача отключит диск, даже если сам тест остановили по времени.
        let detached = try await Task { try await hdiutil.run(["detach", "-force", disk.path]) }.value
        #expect(detached.succeeded, "\(detached.errors)")
        if let failure { throw failure }
    }
}
