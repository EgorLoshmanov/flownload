extension VideoDetails {
    /// Составляет карточку видео из ответа yt-dlp. Как устроен ответ, написано в docs/youtube-formats.md.
    public init(link: VideoLink, answer: YtDlpAnswer) {
        // Остальное YouTube отдаёт по кусочкам или с защитой от копирования.
        let files = answer.formats.filter { $0.protocolName == "https" && !$0.hasDRM }

        let qualities = Dictionary(grouping: files.compactMap(Picture.init), by: \.lines)
            .values.compactMap { $0.max { $0.rank < $1.rank }?.option }
            .sorted { $0.lines < $1.lines }
        let sound = files.filter { $0.videoCodec == nil && $0.audioCodec != nil }
            .max { $0.soundRank < $1.soundRank }

        self.init(
            link: link, title: answer.title, seconds: answer.seconds, thumbnail: answer.thumbnail,
            qualities: qualities, preselected: (qualities.first { $0.lines == 1080 } ?? qualities.last)?.id,
            audioFormatID: sound?.id, audioBytes: sound?.bytes
        )
    }
}

extension YtDlpFormat {
    /// Откроет ли QuickTime такую картинку или звук без преобразования.
    /// AV1 он открывает только на Mac с M3 и новее, поэтому обещать этого нельзя.
    public var opensInQuickTime: Bool {
        let codecs = [videoCodec, audioCodec].compactMap { $0 }
        return !codecs.isEmpty && codecs.allSatisfy { $0.hasPrefix("avc1") || $0.hasPrefix("mp4a") }
    }

    /// yt-dlp пометил файл повреждённым: он намного короче самого видео.
    var isDamaged: Bool { label?.contains("DAMAGED") == true }

    /// Какую звуковую дорожку взять. Чем раньше стоит признак, тем он важнее.
    fileprivate var soundRank: (Int, Int, Int, Int, Double) {
        (
            languagePreference ?? -1,  // оригинал, а не перевод
            isDamaged ? 0 : 1,
            id.contains("-drc") ? 0 : 1,  // без выравнивания громкости
            opensInQuickTime ? 1 : 0,  // AAC
            bitrate ?? 0
        )
    }
}
