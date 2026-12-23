import FlownloadCore
import Foundation
import TestSupport

/// Ролик из samples/youtube и то, что показывает YouTube. Название и длительность взяты из docs/test-videos.md.
struct SampleVideo: Sendable, CustomStringConvertible {
    let id: String
    let title: String
    /// Как в плеере, например «1:10:28».
    let duration: String
    /// Ширина самой подходящей обложки. У части роликов YouTube отдаёт широкие картинки только мелкими.
    var coverWidth = 1280
    /// Сколько у ролика озвучек.
    var tracks = 1

    static let all = [
        SampleVideo(id: "SkVqJ1SGeL0", title: "Caminandes 3: Llamigos", duration: "2:30"),
        SampleVideo(
            id: "4MmIogL_xGw", title: "FREE STOCK VIDEO 4K | Roasted Coffee Beans falling.", duration: "0:10",
            coverWidth: 336
        ),
        SampleVideo(
            id: "CqnavdHw-K8", title: "The 2009 Jeffrey M. Trent Lecture in Cancer Research - Carol Greider",
            duration: "1:10:28", coverWidth: 336
        ),
        shorts,
        SampleVideo(id: "ofTcPT4fzKk", title: "Snow: Masterton NZ 15/08/2011", duration: "0:26", coverWidth: 336),
        dubbed,
        SampleVideo(id: "VIp2uu8C4pE", title: "Fuji XT-100 1080p 60fps test footage", duration: "0:23"),
        hdr,
        SampleVideo(id: "qKBwr9ZWuXE", title: "Richard Fentiman: Introduction from the Chair", duration: "1:22"),
        SampleVideo(
            id: "jgCx9JTahSU",
            title: "FREE STOCK VIDEO 4K | Small City, Empty Street. Dolly Shot. Stock Footage, Copyright Free",
            duration: "0:09"
        ),
        SampleVideo(
            id: "3Dzd4J7kE-8", title: "Newton Lecture 2008: Quantum Information", duration: "1:08:27", coverWidth: 336
        ),
        SampleVideo(id: "7ZabnYTgkDU", title: "🇩🇪 German Traditional Food - Käsespätzle", duration: "0:14"),
        SampleVideo(
            id: "i866PrxB7iQ", title: "Snow Plows in Toronto's Snowmageddon 2008", duration: "0:52", coverWidth: 336
        ),
        SampleVideo(id: "p5EIXOS4FhY", title: "MCL Student profile: Pranjal", duration: "2:05", tracks: 21),
        SampleVideo(
            id: "V5IBgHxSgns", title: "Samsung Galaxy A55 - Sample 1080p video recording at 60fps", duration: "0:30"
        ),
        SampleVideo(id: "Yz2Ji5_ELHU", title: "небо HDR тест", duration: "0:06"),
        // Этого ролика нет в docs/test-videos.md. Самая длинная его дорожка — 1:01:35,6.
        SampleVideo(
            id: "Lohme26To4k", title: "Wikimedia Foundation metrics and activities meeting - October 2015",
            duration: "1:01:35"
        ),
    ]

    /// Код начинается с дефиса, а в названии на YouTube в двух местах стоят по два пробела.
    static let shorts = SampleVideo(
        id: "-kxepo4v5ng", title: "EPIC Volcano Eruption Model 🤯 🌋 | Easy School Project Science! #shorts",
        duration: "0:16"
    )
    static let dubbed = SampleVideo(
        id: "yHqhGDUj3cM", title: "MCL Student profile: Serena", duration: "2:08", tracks: 21
    )
    static let hdr = SampleVideo(id: "6uZBuqQasQk", title: "New Orleans Streetcar [4k30 HDR]", duration: "0:20")

    var description: String { "\(id) \(title)" }
    var link: VideoLink { VideoLink(videoID: id) }
    var file: URL { ProjectPaths.samples.appending(path: "\(id).json") }
    var seconds: Int { duration.split(separator: ":").reduce(0) { $0 * 60 + Int($1)! } }

    func answer() throws -> YtDlpAnswer {
        try YtDlpAnswer(json: Data(contentsOf: file))
    }

    /// Поля ответа, прочитанные без нашего кода: с ними сверяется результат.
    func fields() throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
    }
}
