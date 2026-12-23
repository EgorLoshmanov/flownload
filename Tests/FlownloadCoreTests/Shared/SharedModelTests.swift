import FlownloadCore
import Foundation
import TestSupport
import Testing

struct VideoDetailsTests {
    let quality = QualityOption(label: "1080p", lines: 1080, videoFormatID: "137", videoBytes: 30_000_000, opensInQuickTime: true)

    func video(audioBytes: Int64?) -> VideoDetails {
        VideoDetails(
            link: VideoLink(videoID: "SkVqJ1SGeL0"), title: "Видео", seconds: 150, thumbnail: nil,
            qualities: [quality], preselected: quality.id, audioFormatID: "140", audioBytes: audioBytes
        )
    }

    @Test("Размер складывается из картинки и звука, смотря что выбрано")
    func sizeDependsOnTheSoundChoice() {
        let video = video(audioBytes: 2_000_000)
        #expect(video.bytes(quality: quality, sound: .withSound) == 32_000_000)
        #expect(video.bytes(quality: quality, sound: .withoutSound) == 30_000_000)
        #expect(video.bytes(quality: nil, sound: .soundOnly) == 2_000_000)
    }

    @Test func sizeIsUnknownWhenAnyPartIsUnknown() {
        let video = video(audioBytes: nil)
        #expect(video.bytes(quality: quality, sound: .withSound) == nil)
        #expect(video.bytes(quality: quality, sound: .withoutSound) == 30_000_000)
        #expect(video.bytes(quality: nil, sound: .soundOnly) == nil)
    }

    @Test("Код видео может начинаться с дефиса, адрес от этого не ломается")
    func linkAlwaysPointsToOneVideo() {
        #expect(VideoLink(videoID: "-kxepo4v5ng").url.absoluteString == "https://www.youtube.com/watch?v=-kxepo4v5ng")
    }
}

struct HelperProgramsTests {
    @Test func knowsWhereEachProgramLies() {
        let helpers = HelperPrograms(folder: URL(filePath: "/App/Helpers"))
        #expect(helpers.ytDlp.path == "/App/Helpers/yt-dlp/yt-dlp_macos")
        #expect(helpers.deno.path == "/App/Helpers/deno")
        #expect(helpers.ffmpeg.path == "/App/Helpers/ffmpeg")
    }

    @Test func namesMissingPrograms() throws {
        let folder = try TemporaryFolder()
        _ = try folder.makeProgram(named: "deno", script: "")
        #expect(HelperPrograms(folder: folder.url).missing == ["yt-dlp", "ffmpeg"])
    }
}
