import FlownloadCore
import Foundation
import Testing

/// Правила выбора на коротких придуманных ответах. Здесь то, чего в образцах нет или что в них видно не до конца.
struct MadeUpFormatsTests {
    // MARK: Что попадает в карточку

    @Test("Берутся только файлы, которые можно скачать, с одной картинкой или с одним звуком", arguments: [
        .picture("лучше", "1080p").with { $0.protocol = "m3u8_native" },
        .picture("лучше", "1080p").with { $0.protocol = "http_dash_segments" },
        .picture("лучше", "1080p").with { $0.protocol = nil },
        .picture("лучше", "1080p").with { $0.hasDrm = true },
        .picture("лучше", "1080p").with { $0.acodec = "mp4a.40.2" },
        .sound("лучше", kbps: 256).with { $0.protocol = "m3u8_native" },
        .sound("лучше", kbps: 256).with { $0.hasDrm = true },
        // Что внутри, неизвестно.
        .picture("лучше", "1080p").with { $0.vcodec = nil },
        .sound("лучше", kbps: 256).with { $0.acodec = nil },
    ] as [MadeUpFormat])
    func skipsUnsuitableFormats(format: MadeUpFormat) throws {
        let details = try VideoDetails(.picture("136", "720p"), .sound("140"), format)

        #expect(details.qualities.map(\.videoFormatID) == ["136"])
        #expect(details.audioFormatID == "140")
    }

    @Test("2.2. «1080p Premium» в список не попадает", arguments: [
        "1080p Premium", "1080p60 Premium", "1080p Premium HDR",
    ])
    func hidesPremium(label: String) throws {
        let premium = MadeUpFormat.picture("356", label, kbps: 9000)

        #expect(try VideoDetails(.picture("137", "1080p"), premium).qualities.map(\.videoFormatID) == ["137"])
        #expect(try VideoDetails(.picture("136", "720p"), premium).qualities.map(\.label) == ["720p"])
    }

    @Test("2.2. У каждого качества одна строка — с самой высокой частотой кадров", arguments: [
        (["720p", "720p60"], "720p60"),
        (["720p60", "720p"], "720p60"),
        (["1080p60", "1080p", "1080p50"], "1080p60"),
        // Для порядка важно число, а не текст.
        (["1080p60", "1080p120"], "1080p120"),
    ])
    func keepsTheHighestFrameRate(labels: [String], expected: String) throws {
        let formats = labels.map { MadeUpFormat.picture($0, $0) }
        // Частота важнее кодека, размера кадра и потока.
        let others = formats.map { format in
            format.formatId == expected ? format.with { ($0.vcodec, $0.width, $0.tbr) = ("vp9", 1440, 1) } : format
        }

        for formats in [formats, others] {
            let qualities = try VideoDetails(formats).qualities
            #expect(qualities.map(\.label) == [expected])
            #expect(qualities.map(\.videoFormatID) == [expected])
        }
    }

    @Test("HDR показывается, только если обычного варианта этого качества нет")
    func hdrIsTheLastResort() throws {
        func hdr(_ id: String, _ label: String) -> MadeUpFormat {
            .picture(id, label, "vp9.2", kbps: 9000).with { $0.dynamicRange = "HDR10" }
        }

        let details = try VideoDetails(
            .picture("136", "720p"), hdr("334", "720p60 HDR"),
            hdr("699", "1080p HDR"), hdr("335", "1080p60 HDR"),
            hdr("337", "2160p HDR")
        )

        #expect(details.qualities.map(\.label) == ["720p", "1080p60 HDR", "2160p HDR"])
        #expect(details.qualities.map(\.videoFormatID) == ["136", "335", "337"])
        #expect(details.qualities.map(\.opensInQuickTime) == [true, true, false])
        #expect(details.preselected == "1080p60 HDR")
    }

    // MARK: Подпись

    @Test("Подпись берётся из ответа, даже если кадр другого размера", arguments: [
        // Вертикальное видео — это 1080p, а не 1920p.
        ("1080p", 1080, 1920, "1080p", 1080),
        ("144p", 320, 180, "144p", 144),
        ("1440p50", nil, nil, "1440p50", 1440),
        // Видео на 360 градусов: буква s и пометка после запятой.
        ("2160s60, equi", 3840, 1920, "2160s60", 2160),
        ("1080p, mesh", 1920, 1080, "1080p", 1080),
    ] as [(String, Double?, Double?, String, Int)])
    func trustsTheLabel(label: String, width: Double?, height: Double?, shown: String, lines: Int) throws {
        let quality = try #require(try VideoDetails(.picture("1", label, width: width, height: height)).qualities.first)

        #expect(quality.label == shown)
        #expect(quality.lines == lines)
    }

    @Test("Если подписи нет или она непонятная, она выводится из кадра и частоты", arguments: [
        (nil, 1920, 1080, 30, "SDR", "1080p"),
        (nil, 1080, 1920, 60, "SDR", "1080p60"),
        ("", 1280, 720, 50, "SDR", "720p50"),
        // Так yt-dlp пишет, когда YouTube не прислал подпись.
        ("hd1080", 1920, 1080, 59.94, "SDR", "1080p60"),
        ("hd2160", 3840, 2160, 60, "HDR10", "2160p60 HDR"),
        ("large", 640, 480, 29.97, "SDR", "480p"),
        ("medium", 480, 360, nil, nil, "360p"),
        // YouTube вписывает картинку в кадр 16:9: широкое кино 1920×800 у него тоже 1080p.
        (nil, 1920, 800, 24, "SDR", "1080p"),
        (nil, 426, 178, 24, "SDR", "240p"),
        (nil, 1906, 1072, 30, "SDR", "1080p"),
        (nil, 1080, 1080, 30, "SDR", "1080p"),
        // Между качествами берётся меньшее, а меньше 144p не бывает.
        (nil, 1600, 900, 30, "SDR", "720p"),
        (nil, 5120, 2880, 30, "SDR", "2880p"),
        (nil, 7680, 4320, 60, "SDR", "4320p60"),
        ("tiny", 128, 96, 15, "SDR", "144p"),
    ] as [(String?, Double, Double, Double?, String?, String)])
    func derivesTheLabel(
        label: String?, width: Double, height: Double, fps: Double?, range: String?, shown: String
    ) throws {
        let format = MadeUpFormat.picture("1", label, width: width, height: height)
            .with { ($0.fps, $0.dynamicRange) = (fps, range) }

        let quality = try #require(try VideoDetails(format).qualities.first)

        #expect(quality.label == shown)
        #expect(quality.lines == Int(shown.prefix(while: \.isNumber)))
    }

    // MARK: Какой формат скачивать

    /// Номером формата здесь служит кодек. Чем раньше он в списке, тем больше у него кадр и поток:
    /// если выбран не первый, значит, решил именно кодек.
    @Test("6.1–6.3. Кодек зависит от качества, и QuickTime открывает не всё", arguments: [
        // До 1080p берётся avc1. Если его нет, файл преобразует служба, и предупреждать не о чем.
        ("144p", ["av01.0.00M.08", "vp9", "avc1.4D400C"], "avc1.4D400C", true),
        ("1080p60", ["vp9", "av01.0.09M.08", "avc1.64002A"], "avc1.64002A", true),
        ("1080p", ["vp9", "av01.0.08M.08"], "av01.0.08M.08", true),
        ("480p", ["новый", "vp9"], "vp9", true),
        ("480p", ["новый"], "новый", true),
        // Выше 1080p берётся av01, потом vp9.
        ("1440p", ["avc1.640032", "vp9", "av01.0.12M.08"], "av01.0.12M.08", false),
        ("2160p60", ["avc1.640033", "vp9"], "vp9", false),
        ("4320p", ["новый", "avc1.64003C"], "avc1.64003C", true),
        ("4320p", ["новый"], "новый", false),
    ])
    func picksTheCodec(label: String, codecs: [String], expected: String, opensInQuickTime: Bool) throws {
        let formats = codecs.enumerated().map { index, codec in
            MadeUpFormat.picture(codec, label, codec, width: Double(4000 - index), kbps: Double(9000 - index))
        }

        let qualities = try VideoDetails(formats).qualities

        #expect(qualities.map(\.videoFormatID) == [expected])
        #expect(qualities.map(\.opensInQuickTime) == [opensInQuickTime])
    }

    @Test("Из одинаковых по подписи и кодеку берётся самый большой кадр, а потом самый большой поток", arguments: [
        [
            .picture("меньше кадр", "480p", width: 480, height: 854, kbps: 900),
            .picture("лучше", "480p", width: 608, height: 1080, kbps: 500),
        ],
        // Как у Shorts: форматы 779 и 780.
        [
            .picture("меньше поток", "480p", "vp9", width: 608, height: 1080, kbps: 487),
            .picture("лучше", "480p", "vp9", width: 608, height: 1080, kbps: 869),
        ],
    ] as [[MadeUpFormat]])
    func picksTheBestFile(formats: [MadeUpFormat]) throws {
        #expect(try VideoDetails(formats).qualities.map(\.videoFormatID) == ["лучше"])
        #expect(try VideoDetails(formats.reversed()).qualities.map(\.videoFormatID) == ["лучше"])
    }

    @Test("Файл, который yt-dlp пометил повреждённым, берётся, только если другого нет")
    func avoidsDamagedFiles() throws {
        let picture = MadeUpFormat.picture("299", "1080p60, DAMAGED")
        let sound = MadeUpFormat.sound("140").with { $0.formatNote = "medium, DAMAGED" }
        // Целые файлы хуже во всём остальном.
        let whole = [
            MadeUpFormat.picture("335", "1080p HDR", "vp9.2", width: 1440, kbps: 1).with { $0.dynamicRange = "HDR10" },
            .sound("251-drc", "opus", kbps: 1),
        ]

        let details = try VideoDetails([picture, sound] + whole)
        #expect(details.qualities.map(\.videoFormatID) == ["335"])
        #expect(details.audioFormatID == "251-drc")

        let damaged = try VideoDetails(picture, sound)
        #expect(damaged.qualities.map(\.label) == ["1080p60"])
        #expect(damaged.audioFormatID == "140")
    }

    @Test("2.4. Без 1080p заранее выбрано лучшее качество", arguments: [
        (["720p", "1080p", "1440p"], "1080p"),
        (["720p60", "1080p60", "2160p60"], "1080p60"),
        (["144p", "480p"], "480p"),
        (["720p", "1440p", "2160p"], "2160p"),
        ([], nil),
    ] as [([String], String?)])
    func preselects(labels: [String], expected: String?) throws {
        #expect(try VideoDetails(labels.map { .picture($0, $0) }).preselected == expected)
    }

    // MARK: Звук

    @Test("3.4. Звук: оригинал, обычная громкость, AAC, самый большой поток — в таком порядке", arguments: [
        // Оригинальная дорожка важнее всего: перевод не нужен, даже если он в AAC, с обычной громкостью и целый.
        ([.sound("140-0", kbps: 256), .sound("140-1", preference: 10)], "140-1"),
        ([.sound("140-0", kbps: 256, preference: nil), .sound("140-1", preference: 10)], "140-1"),
        ([.sound("140-0"), .sound("251-1", "opus", preference: 10)], "251-1"),
        ([.sound("140-0"), .sound("140-drc-1", preference: 10)], "140-drc-1"),
        ([.sound("140-0"), .sound("140-1", preference: 10).with { $0.formatNote = "medium, DAMAGED" }], "140-1"),
        // Если оригинал не помечен, лучше дорожка по умолчанию, а рассказ о картинке для незрячих хуже остальных.
        ([.sound("140-0"), .sound("140-1", kbps: 48, preference: 5)], "140-1"),
        ([.sound("140-0", preference: -10), .sound("140-1", kbps: 48)], "140-1"),
        ([.sound("140-0", preference: -10), .sound("140-1", kbps: 48, preference: nil)], "140-1"),
        // Номер озвучки yt-dlp ставит после «drc».
        ([.sound("140-drc", kbps: 130), .sound("140")], "140"),
        ([.sound("140-drc-20", kbps: 130, preference: 10), .sound("140-20", preference: 10)], "140-20"),
        ([.sound("140-drc"), .sound("251", "opus", kbps: 48)], "251"),
        ([.sound("140-drc")], "140-drc"),
        // AAC важнее потока.
        ([.sound("251", "opus", kbps: 160), .sound("139", "mp4a.40.5", kbps: 48)], "139"),
        ([.sound("139", "mp4a.40.5", kbps: 48), .sound("140")], "140"),
        ([.sound("249", "opus", kbps: 50), .sound("251", "opus", kbps: 130)], "251"),
        // Звука нет, или непонятно, что внутри.
        ([.picture("137", "1080p")], nil),
        ([.picture("137", "1080p"), .sound("неизвестно что").with { $0.acodec = nil }], nil),
    ] as [([MadeUpFormat], String?)])
    func picksTheSound(formats: [MadeUpFormat], expected: String?) throws {
        #expect(try VideoDetails(formats).audioFormatID == expected)
        #expect(try VideoDetails(formats.reversed()).audioFormatID == expected)
    }

    // MARK: Неполные ответы

    @Test("2.3. Если размера в ответе нет, он неизвестен, а не равен нулю")
    func sizeCanBeUnknown() throws {
        let details = try VideoDetails(
            .picture("136", "720p").with { $0.filesizeApprox = 7_000_000 }, .picture("137", "1080p"), .sound("140")
        )

        #expect(details.qualities.map(\.videoBytes) == [7_000_000, nil])
        #expect(details.audioFormatID == "140")
        #expect(details.audioBytes == nil)
    }

    @Test("Если картинки нет, остаётся звук, а если нет ничего, карточка пустая")
    func canBeEmpty() throws {
        let sound = try VideoDetails(.sound("140").with { $0.filesize = 2_000_000 })
        #expect(sound.qualities.isEmpty)
        #expect(sound.preselected == nil)
        #expect(sound.audioFormatID == "140")
        #expect(sound.bytes(quality: nil, sound: .soundOnly) == 2_000_000)

        let nothing = try VideoDetails()
        #expect(nothing.title == "Видео")
        #expect(nothing.qualities.isEmpty)
        #expect(nothing.preselected == nil)
        #expect(nothing.audioFormatID == nil)
        #expect(nothing.audioBytes == nil)
    }

    @Test("Картинка без подписи и размера пропускается, а странные числа ничего не ломают")
    func survivesOddFormats() throws {
        let odd = MadeUpFormat.picture("1", "99999999999999999999p", "", width: 9e18, height: 9e18, kbps: 1e300)
            .with { $0.fps = 1e300 }
        let details = try VideoDetails(
            .picture("2", nil, width: nil), .picture("3", "medium", height: nil), odd, odd.with { $0.formatId = "4" },
            .picture("137", "1080p")
        )

        #expect(details.qualities.map(\.label) == ["1080p", "4320p"])
        #expect(details.preselected == "1080p")
    }

    // MARK: QuickTime

    @Test("6.1. QuickTime точно открывает только avc1 и AAC", arguments: [
        ("avc1.640028", "none", true), ("none", "mp4a.40.2", true), ("none", "mp4a.40.5", true),
        ("avc1.42001E", "mp4a.40.2", true),
        ("vp9", "none", false), ("vp9.2", "none", false), ("none", "opus", false), ("новый", "none", false),
        // AV1 открывается только на Mac с M3 и новее, поэтому обещать нельзя.
        ("av01.0.12M.08", "none", false),
        ("vp9", "mp4a.40.2", false), ("avc1.640028", "opus", false),
        // Что внутри, неизвестно.
        ("none", "none", false),
    ])
    func knowsWhatQuickTimeOpens(video: String, audio: String, expected: Bool) throws {
        let answer = try YtDlpAnswer([MadeUpFormat(formatId: "1", vcodec: video, acodec: audio)])

        #expect(answer.formats.map(\.opensInQuickTime) == [expected])
    }
}
