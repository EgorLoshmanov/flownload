@testable import FlownloadCore
import Foundation
import Testing

/// Из чего складывается ход загрузки и что приложение передаёт yt-dlp.
struct TransferTests {
    @Test("Процент — это доля скачанного от картинки и звука вместе")
    func percent() {
        var state = TransferState()
        state.begin(sizes: ["137": 900, "140": 100])

        #expect(state.read(progress("137", 450, of: 900)) == 0.45)
        #expect(state.read(progress("137", 900, of: 900)) == 0.9)
        #expect(state.read(progress("140", 50, of: 100)) == 0.95)
        // Осталось соединить файлы, поэтому это ещё не сто процентов.
        #expect(state.read(progress("140", 100, of: 100)) == 0.99)
        #expect(state.downloaded == 1000)
    }

    @Test("Точный размер важнее того, что назвал YouTube, а примерный годится, если другого нет")
    func sizes() {
        var state = TransferState()
        state.begin(sizes: ["137": 500, "140": 100])
        #expect(state.read(progress("137", 450, of: 900)) == 0.45)

        state = TransferState()
        state.begin(sizes: [:])
        #expect(state.read(#"{"id": "137", "progress": {"downloaded_bytes": 100, "total_bytes_estimate": 400.5}}"#) == 100 / 400.5)
        #expect(state.read(#"{"id": "140", "progress": {"downloaded_bytes": 100}}"#) == 200 / 500.5)
    }

    @Test("Файл, который yt-dlp нашёл уже скачанным, считается целиком")
    func alreadyDownloaded() {
        var state = TransferState()
        state.begin(sizes: ["137": 900, "140": 100])

        #expect(state.read(#"{"id": "137", "progress": {"total_bytes": 900}}"#) == 0.9)
    }

    @Test("С новыми ссылками проценты продолжаются с того же места, и видно, скачалось ли что-то ещё")
    func newLinks() {
        var state = TransferState()
        state.begin(sizes: ["137": 900, "140-1": 100])
        #expect(state.read(progress("137", 600, of: 900)) == 0.6)

        state.begin(sizes: ["137": 900, "140-0": 100])
        #expect(state.downloaded == 600)
        #expect(state.read(progress("137", 300, of: 900)) == 0.6)
        #expect(state.downloaded == 600)
        #expect(state.read(progress("137", 700, of: 900)) == 0.7)
        #expect(state.downloaded == 700)
    }

    @Test("Когда скорость ясна, видно оставшееся время")
    func secondsLeft() {
        var state = TransferState()
        state.begin(sizes: ["137": 1000])

        let left = (0...10).map { second in
            state.read(TransferReport(progress("137", second * 20, of: 1000))!, now: Double(second))?.secondsLeft
        }

        #expect(left.prefix(3) == [nil, nil, nil])
        #expect(left.last == 40)
    }

    @Test("Тишина считается от последней новости, а пока yt-dlp не начал качать, её нет")
    func silence() {
        var state = TransferState()
        state.begin(sizes: ["137": 1000])
        #expect(state.silence(now: 100) == 0)

        // Начал качать файл, но данных ещё нет.
        #expect(state.read(TransferReport(#"{"id": "137"}"#)!, now: 100) == nil)
        #expect(state.silence(now: 105) == 5)
        _ = state.read(TransferReport(progress("137", 1, of: 1000))!, now: 106)
        #expect(state.silence(now: 107) == 1)

        state.begin(sizes: ["137": 1000])
        #expect(state.silence(now: 200) == 0)
    }

    @Test("Посторонние строки в выводе yt-dlp не мешают", arguments: ["", "[download] 5%", "{}", "null", #"{"id": 5}"#])
    func ignoresOtherLines(line: String) {
        #expect(TransferReport(line) == nil)
    }

    @Test("yt-dlp получает только то, без чего не скачать: выбранные форматы целиком и ни слова лишнего", arguments: [
        SampleVideo.shorts, .dubbed,
    ])
    func shortenedAnswer(video: SampleVideo) throws {
        // В образцах этих полей нет: их убрали вместе с личными данными.
        let removed = ["extractor": "youtube", "extractor_key": "Youtube", "webpage_url": video.link.url.absoluteString]
        let original = try video.fields().merging(removed) { $1 }
        let answer = try YtDlpAnswer(json: JSONSerialization.data(withJSONObject: original))
        let details = VideoDetails(link: video.link, answer: answer)
        let ids = try [#require(details.qualities.last).videoFormatID, #require(details.audioFormatID)]
        let formats = ids.map { id in answer.formats.first { $0.id == id }! }

        let info = try #require(JSONSerialization.jsonObject(with: answer.info(for: formats)) as? [String: Any])

        // Без адреса страницы: иначе после любой ошибки yt-dlp сам пошёл бы на YouTube и скачал неизвестно что.
        #expect(Set(info.keys) == ["id", "title", "extractor", "extractor_key", "formats"])
        #expect(info["id"] as? String == video.id)
        let expected = try #require(original["formats"] as? [[String: Any]]).filter { ids.contains($0["format_id"] as? String ?? "") }
        #expect(expected.count == 2)
        #expect((info["formats"] as? NSArray)?.isEqual(to: expected) == true)
    }

    private func progress(_ id: String, _ done: Int, of total: Int) -> String {
        #"{"id": "\#(id)", "progress": {"downloaded_bytes": \#(done), "total_bytes": \#(total)}}"#
    }
}

private extension TransferState {
    /// Доля после этой строки. Время здесь не важно.
    mutating func read(_ line: String) -> Double? {
        read(TransferReport(line)!, now: 0)?.fraction
    }
}
