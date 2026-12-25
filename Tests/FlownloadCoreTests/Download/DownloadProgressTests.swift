import FlownloadCore
import Foundation
import Testing

/// Что видно на экране во время загрузки: признаки 4.2 и 6.5.
@Suite(.needsDownloadPrograms, .timeLimit(.minutes(1)))
struct DownloadProgressTests {
    /// Картинка занимает три четверти загрузки, звук — четверть.
    private static let picture = ServedFormat.fullHD.padded(by: 3_000_000)
    private static let sound = ServedFormat.aac.padded(by: 1_000_000)

    /// Связь рвётся через каждые 700 КБ, поэтому yt-dlp успевает сообщить о ходе загрузки несколько раз.
    private static let inParts: VideoServer.Rule = { _, _ in .cut(after: 700_000) }

    @Test("4.2. Проценты общие для картинки и звука, растут от 0 до 100 и не идут назад")
    func percentGrows() async throws {
        let stand = try await DownloadStand([Self.picture, Self.sound], rule: Self.inParts)

        let progress = try await progress(of: stand)

        let fractions = progress.map(\.fraction)
        #expect(progress.allSatisfy { $0.stage == .downloading })
        #expect(fractions.first == 0)
        #expect(fractions.last == 1)
        #expect(fractions == fractions.sorted())
        #expect(Set(fractions).count > 5)
        // Когда картинка скачана, загрузка ещё не закончена.
        #expect(fractions.contains { 0.7 < $0 && $0 < 0.8 })
        // Сотый процент появляется, только когда файл готов.
        #expect(fractions.filter { $0 > 0.99 } == [1])
        #expect(progress.last?.secondsLeft == 0)
    }

    @Test("4.2. Если YouTube назвал размер неверно или не назвал вовсе, проценты всё равно не идут назад", arguments: [
        (nil, nil), (1000, nil), (nil, 1000), (100_000_000, 100_000_000), (3_000_000, nil),
    ] as [(Int?, Int?)])
    func wrongSizes(picture: Int?, sound: Int?) async throws {
        let stand = try await DownloadStand(
            [Self.picture.declaring(picture), Self.sound.declaring(sound)], rule: Self.inParts
        )

        let fractions = try await progress(of: stand).map(\.fraction)

        #expect(fractions.first == 0)
        #expect(fractions.last == 1)
        #expect(fractions == fractions.sorted())
        #expect(fractions.allSatisfy { 0...1 ~= $0 })
    }

    @Test("4.2. Когда ссылки перестали работать посреди загрузки, проценты продолжаются с того же места")
    func percentSurvivesNewLinks() async throws {
        let stand = try await DownloadStand([Self.picture, Self.sound]) { request, attempt in
            if request.answer > 1 { return .data }
            return attempt < 4 ? .cut(after: 700_000) : .error("403 Forbidden")
        }

        let fractions = try await progress(of: stand).map(\.fraction)

        #expect(stand.questions.count == 2)
        #expect(fractions.contains { 0.3 < $0 && $0 < 0.6 })
        #expect(fractions == fractions.sorted())
        #expect(fractions.last == 1)
    }

    @Test("4.2. Пока соединяются файлы, ста процентов ещё нет, а если это долго, видно, сколько осталось")
    func joiningIsVisible() async throws {
        // Подставной ffmpeg работает так медленно, как настоящий с большим файлом на флешке.
        let stand = try await DownloadStand([.fullHD, .aac], ffmpeg: """
            for step in {1..10}; do echo out_time_us=$((step * 100000)); sleep 0.4; done
            exec "$FFMPEG" "$@"
            """)

        let progress = try await progress(of: stand)

        #expect(progress.contains { $0.fraction == 0.99 && $0.secondsLeft.map { 3...20 ~= $0 } == true })
        #expect(progress.map(\.fraction).filter { $0 > 0.99 } == [1])
    }

    @Test("6.5. За загрузкой видно и преобразование, тоже от 0 до 100")
    func conversionIsVisible() async throws {
        let stand = try await DownloadStand([.fourK, .aac])

        let progress = try await progress(of: stand, "2160p", convert: true)

        let start = try #require(progress.firstIndex { $0.stage == .converting })
        #expect(progress[..<start].allSatisfy { $0.stage == .downloading })
        #expect(progress[start...].allSatisfy { $0.stage == .converting })
        for fractions in [progress[..<start], progress[start...]].map({ $0.map(\.fraction) }) {
            #expect(fractions.first == 0)
            #expect(fractions.last == 1)
            #expect(fractions == fractions.sorted())
        }
    }

    private func progress(
        of stand: DownloadStand, _ quality: String = "1080p", convert: Bool = false
    ) async throws -> [DownloadProgress] {
        let reports = Collected<DownloadProgress>()
        _ = try await stand.downloader.download(stand.request(quality, convert: convert)) { reports.append($0) }
        return reports.all
    }
}
