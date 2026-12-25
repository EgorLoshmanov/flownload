import FlownloadCore
import Foundation
import Testing

/// Карточка видео, составленная из сохранённых ответов YouTube.
struct SampleFormatsTests {
    @Test("2.2. Список качеств как в меню плеера и идёт от худшего к лучшему", arguments: SampleVideo.all)
    func listsQualities(video: SampleVideo) throws {
        let expected = try #require(ExpectedChoice.all[video.id])
        let qualities = try video.details().qualities

        #expect(qualities.map(\.label) == expected.qualities.map(\.key))
        #expect(qualities.map(\.videoFormatID) == expected.qualities.map(\.value))
        #expect(qualities.map(\.lines) == expected.qualities.map { Int($0.key.prefix(while: \.isNumber))! })
    }

    @Test("2.4. Заранее выбрано 1080p, а если его нет, лучшее качество", arguments: SampleVideo.all)
    func preselectsQuality(video: SampleVideo) throws {
        let expected = try #require(ExpectedChoice.all[video.id])

        #expect(try video.details().preselected == expected.preselected)
    }

    @Test("2.3. Размеры такие же, как в ответе и в docs/test-videos.md", arguments: SampleVideo.all)
    func knowsSizes(video: SampleVideo) throws {
        let expected = try #require(ExpectedChoice.all[video.id])
        let formats = try #require(try video.fields()["formats"] as? [[String: Any]])
        func size(_ id: String) -> Int64? {
            formats.first { $0["format_id"] as? String == id }?["filesize"] as? Int64
        }

        let details = try video.details()

        #expect(details.qualities.map(\.videoBytes) == expected.qualities.map { size($0.value) })
        #expect(details.audioBytes == size(expected.sound))
        let total = try #require(details.bytes(quality: details.qualities.last, sound: .withSound))
        #expect((Double(total) / 100_000).rounded() / 10 == expected.megabytes)
    }

    @Test("3.4. Звук — оригинальная дорожка в AAC, без выравнивания громкости", arguments: SampleVideo.all)
    func picksTheOriginalSound(video: SampleVideo) throws {
        let expected = try #require(ExpectedChoice.all[video.id])

        let sound = try video.format(video.details().audioFormatID)

        #expect(sound.id == expected.sound)
        #expect(sound.opensInQuickTime)
        #expect(sound.languagePreference == (video.tracks > 1 ? 10 : -1))
        #expect(sound.label?.contains("DRC") == false)
    }

    @Test("6.1 и 6.2. До 1080p включительно файл открывает QuickTime, выше нужно предупреждение", arguments: SampleVideo.all)
    func knowsWhatQuickTimeOpens(video: SampleVideo) throws {
        let expected = try #require(ExpectedChoice.all[video.id])
        let qualities = try video.details().qualities
        let formats = try qualities.map { try video.format($0.videoFormatID) }

        let upTo1080 = expected.qualities.map { !["1440p", "1440p60", "2160p", "2160p60"].contains($0.key) }
        #expect(qualities.map(\.opensInQuickTime) == upTo1080)
        // Два качества этого ролика есть только в vp9, и служба преобразует их сама.
        #expect(formats.map(\.opensInQuickTime) == (video.id == "Lohme26To4k" ? [true, false, true, false, true] : upTo1080))
    }

    @Test("2.1. Название, длительность и обложка те же, что в ответе", arguments: SampleVideo.all)
    func keepsTheRest(video: SampleVideo) throws {
        let details = try video.details()

        #expect(details.link == video.link)
        #expect(details.title == video.title)
        #expect(details.seconds == video.seconds)
        #expect(try details.thumbnail == video.answer().thumbnail)
    }

    @Test("Если подписей в ответе нет, список получается таким же", arguments: SampleVideo.all)
    func worksWithoutLabels(video: SampleVideo) throws {
        let expected = try #require(ExpectedChoice.all[video.id])

        let qualities = try video.details { formats in
            formats.map { $0.filter { $0.key != "format_note" } }
        }.qualities

        #expect(qualities.map(\.label) == expected.qualities.map(\.key))
        #expect(qualities.map(\.videoFormatID) == expected.qualities.map(\.value))
    }

    @Test("Порядок форматов в ответе ничего не меняет", arguments: SampleVideo.all)
    func orderDoesNotMatter(video: SampleVideo) throws {
        let expected = try #require(ExpectedChoice.all[video.id])

        let details = try video.details { $0.reversed() }

        #expect(details.qualities.map(\.videoFormatID) == expected.qualities.map(\.value))
        #expect(details.audioFormatID == expected.sound)
    }
}

extension SampleVideo {
    fileprivate func details() throws -> VideoDetails {
        try VideoDetails(link: link, answer: answer())
    }

    /// Карточка из того же ответа, в котором изменены форматы.
    fileprivate func details(changing change: ([[String: Any]]) -> [[String: Any]]) throws -> VideoDetails {
        var fields = try fields()
        fields["formats"] = change(try #require(fields["formats"] as? [[String: Any]]))
        return try VideoDetails(link: link, answer: YtDlpAnswer(json: JSONSerialization.data(withJSONObject: fields)))
    }

    fileprivate func format(_ id: String?) throws -> YtDlpFormat {
        try #require(try answer().formats.first { $0.id == id })
    }
}
