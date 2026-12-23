import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признак 2.1: обложка, название и длительность совпадают со страницей YouTube.
/// Проверяется на сохранённых ответах, интернет не нужен.
struct YtDlpAnswerTests {
    @Test("Проверены все сохранённые ответы")
    func everySampleIsChecked() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: ProjectPaths.samples.path)
        let answers = files.filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }

        #expect(Set(answers) == Set(SampleVideo.all.map(\.id)))
    }

    @Test("2.1. Название и длительность как на странице YouTube", arguments: SampleVideo.all)
    func knowsTitleAndDuration(video: SampleVideo) throws {
        let answer = try video.answer()

        #expect(answer.videoID == video.id)
        #expect(answer.title == video.title)
        #expect(answer.seconds == video.seconds)
        #expect(answer.ageLimit == 0)
        #expect(answer.availability == "public")
        #expect(answer.liveStatus == (video.id == "Lohme26To4k" ? "was_live" : "not_live"))
        #expect(!answer.isUnfinishedBroadcast)
        #expect(try answer.json == Data(contentsOf: video.file))
    }

    @Test("2.1. Обложка широкая, без чёрных полос и не больше, чем нужно окну", arguments: SampleVideo.all)
    func picksTheCover(video: SampleVideo) throws {
        let cover = try #require(try video.answer().thumbnail?.absoluteString)

        // Размер указан только у тех картинок, которые точно есть. Чёрные полосы бывают у картинок 4:3.
        let images = try #require(try video.fields()["thumbnails"] as? [[String: Any]])
        let image = try #require(images.first { $0["url"] as? String == cover })
        let width = try #require(image["width"] as? Double)
        let height = try #require(image["height"] as? Double)
        #expect(cover.contains("/\(video.id)/"))
        #expect(width == Double(video.coverWidth))
        #expect(abs(width / height - 16 / 9) < 0.02)
    }

    @Test("Из форматов ничего не потеряно и не перепутано", arguments: SampleVideo.all)
    func readsEveryFormat(video: SampleVideo) throws {
        let formats = try video.answer().formats
        let expected = try #require(try video.fields()["formats"] as? [[String: Any]])

        #expect(formats.map(\.id) == expected.map { $0["format_id"] as? String })
        for (format, fields) in zip(formats, expected) {
            func codec(_ name: String) -> String? {
                fields[name] as? String == "none" ? nil : fields[name] as? String
            }
            // У дробных чисел JSONSerialization ошибается в последнем знаке.
            func number(_ name: String) -> Float? {
                (fields[name] as? Double).map(Float.init)
            }
            #expect(format.fileExtension == fields["ext"] as? String)
            #expect(format.protocolName == fields["protocol"] as? String)
            #expect(format.label == fields["format_note"] as? String)
            #expect(format.videoCodec == codec("vcodec"))
            #expect(format.audioCodec == codec("acodec"))
            #expect(format.width == fields["width"] as? Int)
            #expect(format.height == fields["height"] as? Int)
            #expect(format.fps.map(Float.init) == number("fps"))
            #expect(format.isHDR == (fields["dynamic_range"] as? String == "HDR10"))
            #expect(format.bytes == fields["filesize"] as? Int64 ?? fields["filesize_approx"] as? Int64)
            #expect(format.bitrate.map(Float.init) == number("tbr"))
            #expect(format.language == fields["language"] as? String)
            #expect(format.languagePreference == fields["language_preference"] as? Int)
            #expect(format.hasDRM == (fields["has_drm"] as? Bool ?? false))
        }
    }

    @Test("3.4. Видны все озвучки, а оригинальная помечена", arguments: SampleVideo.all)
    func knowsEverySoundTrack(video: SampleVideo) throws {
        let sound = try video.answer().formats.filter {
            $0.protocolName == "https" && $0.videoCodec == nil && $0.audioCodec != nil
        }

        #expect(Set(sound.map(\.language)).count == video.tracks)
        let original = sound.filter { $0.languagePreference == 10 }
        #expect(Set(original.map(\.language)) == (video.tracks > 1 ? ["en-US"] : []))
        #expect(original.contains { $0.audioCodec == "mp4a.40.2" } == (video.tracks > 1))
    }

    @Test func describesPictureAndSound() throws {
        let formats = try SampleVideo.hdr.answer().formats

        let picture = try #require(formats.first { $0.id == "337" })
        #expect(picture.fileExtension == "webm")
        #expect(picture.protocolName == "https")
        #expect(picture.label == "2160p HDR")
        #expect(picture.videoCodec == "vp9.2")
        #expect(picture.audioCodec == nil)
        #expect(picture.width == 3840)
        #expect(picture.height == 2160)
        #expect(picture.fps == 30)
        #expect(picture.isHDR)
        #expect(picture.bytes == 58_861_217)
        #expect(picture.bitrate == 23560.979)
        #expect(!picture.hasDRM)

        let sound = try #require(formats.first { $0.id == "140" })
        #expect(sound.fileExtension == "m4a")
        #expect(sound.videoCodec == nil)
        #expect(sound.audioCodec == "mp4a.40.2")
        #expect(sound.width == nil)
        #expect(!sound.isHDR)
        #expect(sound.bytes == 325_430)

        // Точного размера у этого формата нет, остаётся примерный.
        let both = try #require(formats.first { $0.id == "18" })
        #expect(both.videoCodec == "avc1.42001E")
        #expect(both.audioCodec == "mp4a.40.2")
        #expect(both.bytes == 1_588_021)
    }

    @Test("Видео с возрастным ограничением узнаётся и по самому ответу")
    func knowsAgeLimit() throws {
        let sample = ProjectPaths.samples.appending(path: "errors/HtVdAasjOgU-default.json")
        let fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: sample)) as? [String: Any])

        let answer = try YtDlpAnswer(json: JSONSerialization.data(withJSONObject: #require(fields["stdout"])))

        #expect(answer.ageLimit == 18)
        #expect(answer.availability == "needs_auth")
        #expect(answer.title == "The Witcher 3: Wild Hunt - The Sword Of Destiny Trailer")
        #expect(answer.seconds == 141)
    }
}

/// Поля приходят пустыми, пропущенными, дробными и незнакомыми. Из-за этого нельзя терять весь ответ.
struct YtDlpOddAnswerTests {
    @Test("Странные форматы и поля пропускаются, остальное остаётся")
    func oddFormatsDoNotBreakTheAnswer() throws {
        let answer = try YtDlpAnswer(#"""
            {
                "id": "SkVqJ1SGeL0", "title": "Видео", "description": "оборванный эмодзи \ud83d", "новое поле": [1, {}],
                "duration": "150", "age_limit": "18", "live_status": 5, "availability": null, "thumbnail": {},
                "thumbnails": [null, 7, "x", {"url": null, "width": 1280, "height": 720}, {"width": 1280, "height": 720}],
                "formats": [
                    null, 5, "137", [], {}, {"format_id": null}, {"ext": "mp4"},
                    {
                        "format_id": "137", "ext": null, "protocol": 5, "format_note": ["1080p"], "vcodec": null,
                        "acodec": {}, "width": "1920", "height": 1e300, "fps": "30", "dynamic_range": 1,
                        "filesize": 1e30, "filesize_approx": "много", "tbr": 0, "language": 1,
                        "language_preference": "10", "has_drm": "maybe", "новое поле": {"a": [1]}
                    },
                    {"format_id": "140", "acodec": "mp4a.40.2", "vcodec": "none"}
                ]
            }
            """#)

        #expect(answer.videoID == "SkVqJ1SGeL0")
        #expect(answer.title == "Видео")
        #expect(answer.seconds == nil)
        #expect(answer.thumbnail == nil)
        #expect(answer.ageLimit == 0)
        #expect(answer.liveStatus == nil)
        #expect(answer.availability == nil)
        #expect(answer.formats.map(\.id) == ["137", "140"])
        let odd = try #require(answer.formats.first)
        #expect(odd.fileExtension == nil && odd.protocolName == nil && odd.label == nil)
        #expect(odd.videoCodec == nil && odd.audioCodec == nil)
        #expect(odd.width == nil && odd.height == nil && odd.fps == nil && !odd.isHDR)
        #expect(odd.bytes == nil && odd.bitrate == 0)
        #expect(odd.language == nil && odd.languagePreference == nil && !odd.hasDRM)
        #expect(answer.formats.last?.audioCodec == "mp4a.40.2")
    }

    @Test("Целые и дробные числа читаются одинаково")
    func numbersCanBeWholeOrFractional() throws {
        let answer = try YtDlpAnswer(#"""
            {
                "id": "SkVqJ1SGeL0", "title": "Видео", "duration": 150.9, "age_limit": 18.0,
                "formats": [{
                    "format_id": "299", "width": 1920.0, "height": 1080, "fps": 59.94, "filesize": 1000000.4,
                    "tbr": 5760, "language_preference": -1.0
                }]
            }
            """#)

        #expect(answer.seconds == 150)
        #expect(answer.ageLimit == 18)
        let format = try #require(answer.formats.first)
        #expect(format.width == 1920 && format.height == 1080 && format.fps == 59.94)
        #expect(format.bytes == 1_000_000 && format.bitrate == 5760 && format.languagePreference == -1)
    }

    @Test("Из всех полей обязателен только код видео")
    func onlyTheCodeIsRequired() throws {
        let answer = try YtDlpAnswer(#"{"id": "SkVqJ1SGeL0"}"#)

        #expect(answer.title == "SkVqJ1SGeL0")
        #expect(answer.seconds == nil && answer.thumbnail == nil && answer.liveStatus == nil && answer.formats == [])
    }

    @Test("Если вместо сведений о видео пришло что-то другое, это ошибка, а не падение", arguments: [
        "", " ", "null", "[]", "{}", "5", "\"id\"", "Traceback (most recent call last):", "<html></html>",
        #"{"id": null, "title": "Видео"}"#, #"{"id": ""}"#, #"{"id": "SkVqJ1SGeL0", "title": "оборв"#, "\u{0}\u{1}",
    ])
    func anythingElseIsAFailure(text: String) throws {
        let failure = #expect(throws: YtDlpFailure.self) { try YtDlpAnswer(text) }

        #expect(failure?.exitCode == 0)
        #expect(failure?.message.isEmpty == false)
    }

    @Test("Лишние пробелы и переводы строк в названии сжимаются, остальное не меняется", arguments: [
        ("  Два   слова \\n\\n и\\tещё\\r\\nодно  ", "Два слова и ещё одно"),
        ("🇩🇪  «Käse»: 50/50 #shorts\\u00a0\\u00a0!", "🇩🇪 «Käse»: 50/50 #shorts !"),
        // Одиночный широкий пробел в японских названиях стоит нарочно.
        ("動画　タイトル", "動画　タイトル"),
        (" \\n ", "SkVqJ1SGeL0"),
    ])
    func tidiesTheTitle(raw: String, expected: String) throws {
        #expect(try YtDlpAnswer(#"{"id": "SkVqJ1SGeL0", "title": "\#(raw)"}"#).title == expected)
    }

    @Test("Точная длительность берётся у дорожки, которую играет плеер, иначе — из ответа", arguments: [
        // Как у ролика №10: Opus — 9,98 секунды, AAC — 10,007.
        (10, [Track("251", "opus", 3.841, 9.981), Track("140", "mp4a.40.2", 130.104, 10.007)], 9),
        // Нет Opus: берётся лучший AAC, у второго длительность другая.
        (53, [Track("139", "mp4a.40.5", 47.679, 53.1), Track("140", "mp4a.40.2", 95.185, 52.825)], 52),
        // Картинка длиннее звука, а поток у неё больше.
        (53, [Track("137", nil, 2036.27, 53.2), Track("140", "mp4a.40.2", 95.185, 52.825)], 52),
        // Озвучка длиннее оригинала.
        (126, [Track("251-0", "opus", 130, 126.2), Track("251-20", "opus", 106.641, 125.501, preference: 10)], 125),
        // Звука нет совсем, остаётся картинка.
        (11, [Track("137", nil, 2036.27, 10.96)], 10),
        // Ровно 10 секунд: из-за округления внутри yt-dlp они не должны превратиться в 9.
        (10, [Track("251", "opus", 121.025, 10)], 10),
        (10, [Track("251", "opus", 3.937, 10.001)], 10),
        // Точных данных нет, или они не похожи на правду.
        (150, [], 150),
        (150, [Track("251", "opus", 121.025, 3)], 150),
        (nil, [Track("251", "opus", 121.025, 20.001)], 20),
        (nil, [], nil),
    ] as [(Int?, [Track], Int?)])
    func durationMatchesThePlayer(duration: Int?, tracks: [Track], expected: Int?) throws {
        let answer = try YtDlpAnswer(#"""
            {"id": "SkVqJ1SGeL0", "duration": \#(duration.map(String.init) ?? "null"), "formats": [\#(
                tracks.map(\.json).joined(separator: ",")
            )]}
            """#)

        #expect(answer.seconds == expected)
    }

    @Test("Обложка: самая маленькая из широких от 640 точек, а если таких нет, самая большая", arguments: [
        ([(1920, 1080), (1280, 720), (320, 180), (640, 480), (480, 360)], "1280x720"),
        ([(1920, 1080), (640, 360)], "640x360"),
        ([(1920, 1080), (480, 360)], "1920x1080"),
        ([(480, 360), (168, 94), (336, 188), (320, 180)], "336x188"),
        // Широких нет совсем: вертикальная, квадратная, 4:3. Остаётся та, которую выбрал сам yt-dlp.
        ([(1080, 1920), (900, 900), (640, 480), (1280, 0)], "own"),
    ])
    func picksASuitableCover(sizes: [(Int, Int)], expected: String) throws {
        let images = sizes.map { #"{"url": "https://i.ytimg.com/\#($0)x\#($1)", "width": \#($0), "height": \#($1)}"# }
        let answer = try YtDlpAnswer(#"""
            {
                "id": "SkVqJ1SGeL0", "thumbnail": "https://i.ytimg.com/own",
                "thumbnails": [{"url": "https://i.ytimg.com/guess"}, \#(images.joined(separator: ","))]
            }
            """#)

        #expect(answer.thumbnail?.absoluteString == "https://i.ytimg.com/\(expected)")
    }

    @Test("Незаконченный эфир и премьера отличаются от обычного видео", arguments: [
        ("is_live", true), ("is_upcoming", true), ("post_live", true), ("was_live", false), ("not_live", false),
        ("что-то новое", false),
    ])
    func knowsUnfinishedBroadcasts(status: String, expected: Bool) throws {
        let answer = try YtDlpAnswer(#"{"id": "SkVqJ1SGeL0", "live_status": "\#(status)"}"#)

        #expect(answer.liveStatus == status)
        #expect(answer.isUnfinishedBroadcast == expected)
    }
}

/// Дорожка с точной длительностью в секундах. Размер считается так же, как в yt-dlp.
struct Track: Sendable {
    let json: String

    init(_ id: String, _ sound: String?, _ bitrate: Double, _ seconds: Double, preference: Int = -1) {
        json = #"""
            {
                "format_id": "\#(id)", "vcodec": "\#(sound == nil ? "avc1.640028" : "none")", "acodec": "\#(sound ?? "none")",
                "tbr": \#(bitrate), "filesize_approx": \#(Int(seconds * bitrate * 125)), "language_preference": \#(preference)
            }
            """#
    }
}

extension YtDlpAnswer {
    fileprivate init(_ text: String) throws {
        try self.init(json: Data(text.utf8))
    }
}
