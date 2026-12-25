import AVFoundation
import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Что лежит в готовом файле. yt-dlp и ffmpeg настоящие, а картинку и звук вместо YouTube отдаёт этот компьютер.
@Suite(.needsDownloadPrograms, .timeLimit(.minutes(1)))
struct DownloadedFileTests {
    @Test("3.1, 4.1, 6.1. Со звуком: картинка нужного качества и звук, которые не расходятся")
    func withSound() async throws {
        let stand = try await DownloadStand([.fullHD, .fourK, .aac, .opus])

        let file = try await stand.download("1080p")

        #expect(stand.saved == ["Видео - 100% - тест (1080p).mp4"])
        #expect(file.path == stand.folder.appending(path: stand.saved[0]).path)
        try await expectFullHD(file)
        // Ни картинка, ни звук не перекодированы, поэтому они не стали хуже.
        #expect(try await packets("v:0", of: file) == packets("v:0", of: ServedFormat.fullHD.url))
        #expect(try await packets("a:0", of: file) == packets("a:0", of: ServedFormat.aac.url))
        #expect(Set(stand.server.requests.all.map(\.format)) == ["137", "140"])
        try await stand.expectNothingLeft()
    }

    @Test("3.2. Без звука: только картинка")
    func withoutSound() async throws {
        let stand = try await DownloadStand([.fullHD, .aac])

        let file = try await stand.download("1080p", .withoutSound)

        let video = try await PlayedFile(file)
        #expect(video.isPlayable)
        #expect(video.videoCodec == "avc1")
        #expect(video.frames.map(\.number) == Array(0..<60))
        #expect(video.audioCodec == nil)
        #expect(stand.saved == ["Видео - 100% - тест (1080p).mp4"])
        #expect(stand.server.requests.all.map(\.format) == ["137"])
        try await stand.expectNothingLeft()
    }

    @Test("3.3. Только звук: файл M4A без картинки, который открывает QuickTime", arguments: [ServedFormat.aac, .opus])
    func soundOnly(sound: ServedFormat) async throws {
        let stand = try await DownloadStand([.fullHD, sound])

        let file = try await stand.download(nil, .soundOnly)

        #expect(stand.saved == ["Видео - 100% - тест.m4a"])
        let asset = AVURLAsset(url: file)
        #expect(try await asset.load(.isPlayable))
        #expect(try await asset.loadTracks(withMediaType: .video).isEmpty)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        #expect(try await track.load(.formatDescriptions).first?.mediaSubType == .mpeg4AAC)
        #expect(try await abs(asset.load(.duration).seconds - 2) < 0.05)
        // Первые четыре байта после длины и «ftyp» — вид файла. По нему его узнаёт и приложение «Музыка».
        #expect(try Data(contentsOf: file)[4..<12] == Data("ftypM4A ".utf8))
        #expect(stand.server.requests.all.map(\.format) == [sound.id])
        try await stand.expectNothingLeft()
    }

    @Test("3.4. Из нескольких озвучек берётся оригинальная", arguments: [SoundChoice.withSound, .soundOnly])
    func originalLanguage(sound: SoundChoice) async throws {
        let stand = try await DownloadStand([
            .fullHD, .aac.dubbed(as: "140-0", "en", preference: -1), .aac.dubbed(as: "140-1", "ru", preference: 10),
            .aac.dubbed(as: "140-2", "es", preference: -1),
        ])

        _ = try await stand.download(sound == .soundOnly ? nil : "1080p", sound)

        #expect(stand.server.requests.all.map(\.format).filter { $0 != "137" } == ["140-1"])
    }

    @Test("6.3. Без галочки видео выше 1080p сохраняется как есть", arguments: [ServedFormat.aac, .opus])
    func highQualityIsUntouched(sound: ServedFormat) async throws {
        let stand = try await DownloadStand([.fullHD, .fourK, sound])

        let file = try await stand.download("2160p")

        #expect(stand.saved == ["Видео - 100% - тест (2160p).mp4"])
        // Картинка и звук совпадают с тем, что отдал YouTube, до последнего байта.
        #expect(try await packets("v:0", of: file) == packets("v:0", of: ServedFormat.fourK.url))
        #expect(try await packets("a:0", of: file) == packets("a:0", of: sound.url))
        try await stand.expectNothingLeft()
    }

    @Test("6.4. С галочкой видео выше 1080p открывается в QuickTime, а разрешение прежнее", arguments: [ServedFormat.aac, .opus])
    func highQualityIsConverted(sound: ServedFormat) async throws {
        let stand = try await DownloadStand([.fullHD, .fourK, sound])

        let file = try await stand.download("2160p", convert: true)

        #expect(stand.saved == ["Видео - 100% - тест (2160p).mp4"])
        try await expectConverted(file)
        try await stand.expectNothingLeft()
    }

    @Test("6.1. Редкое 1080p, которое QuickTime не откроет, преобразуется само")
    func unusualFullHDIsConverted() async throws {
        let stand = try await DownloadStand([.fullHDInVP9, .aac])

        try await expectConverted(stand.download("1080p"))
    }

    @Test("6.1. Если звук есть только в Opus, перекодируется он один, а картинка остаётся как была")
    func unusualSoundIsEncoded() async throws {
        let stand = try await DownloadStand([.fullHD, .opus])

        let file = try await stand.download("1080p")

        try await expectFullHD(file)
        #expect(try await packets("v:0", of: file) == packets("v:0", of: ServedFormat.fullHD.url))
    }

    @Test("5.2. Если такой файл уже есть, новый получает номер, а старый не меняется")
    func keepsExistingFiles() async throws {
        let stand = try await DownloadStand([.fullHD, .aac])
        let old = stand.folder.appending(path: "Видео - 100% - тест (1080p).mp4")
        try Data("старое".utf8).write(to: old)

        let file = try await stand.download("1080p")

        #expect(file.lastPathComponent == "Видео - 100% - тест (1080p) 2.mp4")
        #expect(stand.saved.count == 2)
        #expect(try Data(contentsOf: old) == Data("старое".utf8))
    }

    // MARK: Помощники

    private func expectFullHD(_ file: URL, _ location: SourceLocation = #_sourceLocation) async throws {
        let video = try await PlayedFile(file)
        #expect(video.isPlayable, sourceLocation: location)
        #expect(video.videoCodec == "avc1", sourceLocation: location)
        #expect(video.width == 1920 && video.height == 1080, sourceLocation: location)
        #expect(video.frames.map(\.number) == Array(0..<60), sourceLocation: location)
        #expect(video.frames.allSatisfy { abs($0.time - Double($0.number) / 30) < 0.001 }, sourceLocation: location)
        expectSoundInStep(video, location)
    }

    private func expectConverted(_ file: URL, _ location: SourceLocation = #_sourceLocation) async throws {
        let video = try await PlayedFile(file)
        #expect(video.isPlayable, sourceLocation: location)
        #expect(video.videoCodec == "hvc1", sourceLocation: location)
        #expect(video.width == 3840 && video.height == 2160, sourceLocation: location)
        #expect(video.frames.map(\.number) == Array(0..<60), sourceLocation: location)
        expectSoundInStep(video, location)
    }

    /// Квадрат на картинке загорается, когда начинается сигнал.
    private func expectSoundInStep(_ video: PlayedFile, _ location: SourceLocation) {
        #expect(video.audioCodec == "aac", sourceLocation: location)
        #expect(video.flashes.count == 5, sourceLocation: location)
        #expect(video.beeps.count == 5, sourceLocation: location)
        #expect(zip(video.flashes, video.beeps).allSatisfy { abs($0 - $1) <= 0.04 }, sourceLocation: location)
    }
}
