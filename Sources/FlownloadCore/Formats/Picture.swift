/// Картинка без звука, из которой может получиться строка в списке качеств.
struct Picture {
    let format: YtDlpFormat
    /// Подпись, как в меню плеера: «1080p60» или «2160p HDR».
    let label: String
    /// Число строк из подписи.
    let lines: Int
    /// Число кадров из подписи. У «1080p» его нет, тогда это 0.
    let frames: Int

    init?(_ format: YtDlpFormat) {
        guard format.videoCodec != nil, format.audioCodec == nil else { return nil }
        // Для «1080p Premium» нужна платная подписка.
        if format.label?.contains("Premium") == true { return nil }

        // У видео на 360 градусов вместо p стоит s, а после подписи бывают пометки: «2160s60, mesh».
        if let match = format.label?.prefixMatch(of: #/(\d+)[ps](\d*)( HDR)?/#), let lines = Int(match.1) {
            label = String(match.0)
            self.lines = lines
            frames = Int(match.2) ?? 0
        } else if let width = format.width, let height = format.height {
            let fps = format.fps.flatMap { Int(exactly: $0.rounded()) } ?? 0
            lines = Self.lines(width: Double(width), height: Double(height))
            frames = fps > 30 ? fps : 0
            label = "\(lines)p" + (frames > 0 ? "\(frames)" : "") + (format.isHDR ? " HDR" : "")
        } else {
            return nil
        }
        self.format = format
    }

    /// Каким качеством YouTube подписал бы такой кадр. Он вписывает картинку в кадр 16:9
    /// и берёт ближайшее качество снизу: 1920×800 — это 1080p, а 608×1080 — 480p.
    private static func lines(width: Double, height: Double) -> Int {
        let room = max(min(width, height), max(width, height) * 9 / 16)
        // Небольшой запас нужен, потому что стороны кадра округлены: из 426×178 выходит 239,6.
        return [4320, 2880, 2160, 1440, 1080, 720, 480, 360, 240].first { Double($0) <= room * 1.05 } ?? 144
    }

    /// Какой из форматов одного качества взять. Чем раньше стоит признак, тем он важнее.
    var rank: (Int, Int, Int, Int, Double, Double) {
        // До 1080p включительно нужен avc1: его открывает QuickTime.
        // Выше его обычно нет, а av01 весит меньше, чем vp9.
        let codecs = lines <= 1080 ? ["vp9", "av01", "avc1"] : ["avc1", "vp9", "av01"]
        return (
            format.isDamaged ? 0 : 1,
            format.isHDR ? 0 : 1,  // HDR, только если обычного варианта нет
            frames,  // 720p60, а не 720p
            codecs.firstIndex { format.videoCodec?.hasPrefix($0) == true } ?? -1,
            Double(format.width ?? 0) * Double(format.height ?? 0),
            format.bitrate ?? 0
        )
    }

    var option: QualityOption {
        QualityOption(
            label: label, lines: lines, videoFormatID: format.id, videoBytes: format.bytes,
            // До 1080p включительно неподходящий файл служба преобразует сама, без вопроса.
            opensInQuickTime: lines <= 1080 || format.opensInQuickTime
        )
    }
}
