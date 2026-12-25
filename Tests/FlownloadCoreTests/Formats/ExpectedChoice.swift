/// Что должно получиться из ролика. Составлено по docs/test-videos.md и по самим образцам.
struct ExpectedChoice: Sendable {
    /// Строки списка: подпись и номер формата, который нужно скачать.
    let qualities: KeyValuePairs<String, String>
    let preselected: String
    var sound = "140"
    /// Сколько миллионов байт весит лучшее качество вместе со звуком. Без пометки — число из docs/test-videos.md.
    let megabytes: Double

    /// По кодам видео, в том же порядке, что в docs/test-videos.md.
    static let all: [String: ExpectedChoice] = [
        "SkVqJ1SGeL0": ExpectedChoice(
            qualities: ["144p": "160", "240p": "133", "360p": "134", "480p": "135", "720p": "136", "1080p": "137"],
            preselected: "1080p", megabytes: 40.0
        ),
        // Выше 1080p берётся av01. В docs посчитан vp9, он тяжелее: 12,0.
        "4MmIogL_xGw": ExpectedChoice(
            qualities: [
                "144p": "160", "240p": "133", "360p": "134", "480p": "135", "720p": "136", "1080p": "137",
                "1440p": "400", "2160p": "401",
            ],
            preselected: "1080p", megabytes: 7.3
        ),
        // Под подписью 144p есть кадры 256×144 и 320×180.
        "CqnavdHw-K8": ExpectedChoice(qualities: ["144p": "133"], preselected: "144p", megabytes: 97.5),
        // Под подписью 480p есть кадр 608×1080, но не в avc1.
        "-kxepo4v5ng": ExpectedChoice(
            qualities: ["144p": "160", "240p": "133", "360p": "134", "480p": "135", "720p": "136", "1080p": "137"],
            preselected: "1080p", megabytes: 8.6
        ),
        "ofTcPT4fzKk": ExpectedChoice(
            qualities: ["144p": "160", "360p": "134", "480p": "135"], preselected: "480p", megabytes: 3.3
        ),
        "yHqhGDUj3cM": ExpectedChoice(
            qualities: ["144p": "160", "360p": "134", "720p": "136", "1080p": "137"],
            preselected: "1080p", sound: "140-20", megabytes: 30.4
        ),
        // Есть и 720p, но в меню только 720p60.
        "VIp2uu8C4pE": ExpectedChoice(
            qualities: ["144p": "160", "360p": "134", "720p60": "298", "1080p60": "299"],
            preselected: "1080p60", megabytes: 17.9
        ),
        // Каждое качество есть и в HDR. В docs посчитан 2160p HDR: 59,2.
        "6uZBuqQasQk": ExpectedChoice(
            qualities: [
                "144p": "160", "240p": "133", "360p": "134", "480p": "135", "720p": "136", "1080p": "137",
                "1440p": "271", "2160p": "313",
            ],
            preselected: "1080p", megabytes: 33.7
        ),
        "qKBwr9ZWuXE": ExpectedChoice(
            qualities: ["144p": "160", "360p": "134", "720p": "136", "1080p": "137"],
            preselected: "1080p", megabytes: 25.5
        ),
        "jgCx9JTahSU": ExpectedChoice(
            qualities: [
                "144p": "160", "240p": "133", "360p": "134", "480p": "135", "720p": "136", "1080p": "137",
                "1440p": "271", "2160p": "313",
            ],
            preselected: "1080p", megabytes: 7.2
        ),
        // В меню Chrome нет 144p, потому что в vp9 такого качества у ролика нет, а в avc1 есть.
        "3Dzd4J7kE-8": ExpectedChoice(
            qualities: ["144p": "160", "360p": "134"], preselected: "360p", megabytes: 189.6
        ),
        "7ZabnYTgkDU": ExpectedChoice(
            qualities: ["144p": "160", "240p": "133", "360p": "134", "480p": "135", "720p60": "298", "1080p60": "299"],
            preselected: "1080p60", megabytes: 10.4
        ),
        "i866PrxB7iQ": ExpectedChoice(
            qualities: ["144p": "160", "360p": "134", "480p": "135"], preselected: "480p", megabytes: 7.7
        ),
        "p5EIXOS4FhY": ExpectedChoice(
            qualities: ["144p": "160", "360p": "134", "720p": "136", "1080p": "137"],
            preselected: "1080p", sound: "140-20", megabytes: 34.0
        ),
        "V5IBgHxSgns": ExpectedChoice(
            qualities: ["144p": "160", "360p": "134", "720p60": "298", "1080p60": "299"],
            preselected: "1080p60", megabytes: 22.6
        ),
        // Каждое качество есть и в HDR, причём все они с 60 кадрами. В docs посчитан 2160p60 HDR: 25,2.
        "Yz2Ji5_ELHU": ExpectedChoice(
            qualities: [
                "144p": "160", "240p": "133", "360p": "134", "480p": "135", "720p60": "298", "1080p60": "299",
                "1440p60": "308", "2160p60": "315",
            ],
            preselected: "1080p60", megabytes: 13.6
        ),
        // Этого ролика в docs/test-videos.md нет. 240p и 480p у него есть только в vp9.
        "Lohme26To4k": ExpectedChoice(
            qualities: ["144p": "160", "240p": "242", "360p": "134", "480p": "244", "720p": "136"],
            preselected: "720p", megabytes: 322.2
        ),
    ]
}
