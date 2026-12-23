/// Один формат из ответа yt-dlp: картинка, звук или то и другое вместе.
public struct YtDlpFormat: Sendable, Equatable {
    /// Номер, например «137» или «140-20». Верен только внутри одного ответа.
    public let id: String
    /// Расширение файла: `mp4`, `webm`, `m4a`.
    public let fileExtension: String?
    /// Как скачивается. Приложению подходит только `https`.
    public let protocolName: String?
    /// Подпись качества, как в меню плеера: «1080p60», «2160p HDR». У звука — громкость и язык.
    public let label: String?
    /// Нет, если в формате только звук или кодек неизвестен.
    public let videoCodec: String?
    /// Нет, если в формате только картинка или кодек неизвестен.
    public let audioCodec: String?
    public let width: Int?
    public let height: Int?
    /// Кадров в секунду.
    public let fps: Double?
    public let isHDR: Bool
    /// Размер файла. Если точного YouTube не прислал, то примерный.
    public let bytes: Int64?
    /// Средний поток, килобит в секунду.
    public let bitrate: Double?
    /// Язык озвучки, например `en-US`.
    public let language: String?
    /// У оригинальной озвучки 10, у единственной −1.
    public let languagePreference: Int?
    /// Защищён от копирования, скачать нельзя.
    public let hasDRM: Bool

    /// Длительность с точностью до миллисекунды. Сам yt-dlp её не пишет, но по ней посчитан примерный размер.
    let milliseconds: Double?

    /// Без номера формат скачать нельзя, поэтому такой не читается.
    init?(_ fields: LooseFields) {
        guard let id = fields.text("format_id") else { return nil }
        func codec(_ name: String) -> String? {
            fields.text(name).flatMap { $0 == "none" ? nil : $0 }
        }

        self.id = id
        fileExtension = fields.text("ext")
        protocolName = fields.text("protocol")
        label = fields.text("format_note")
        videoCodec = codec("vcodec")
        audioCodec = codec("acodec")
        width = fields.whole("width")
        height = fields.whole("height")
        fps = fields.number("fps")
        isHDR = fields.text("dynamic_range").map { $0 != "SDR" } ?? false
        bytes = fields.whole("filesize") ?? fields.whole("filesize_approx")
        bitrate = fields.number("tbr")
        language = fields.text("language")
        languagePreference = fields.whole("language_preference")
        hasDRM = fields.flag("has_drm") ?? false

        // yt-dlp отбрасывает дробную часть размера. Половина байта возвращает в среднем столько же.
        if let bitrate, bitrate > 0, let size = fields.number("filesize_approx") {
            milliseconds = ((size + 0.5) * 8 / bitrate).rounded()
        } else {
            milliseconds = nil
        }
    }
}
