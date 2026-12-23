import Foundation

/// Ответ yt-dlp о видео: только то, что нужно приложению.
public struct YtDlpAnswer: Sendable, Equatable {
    public let videoID: String
    /// Название в одну строку, без лишних пробелов. Если его нет, здесь код видео.
    public let title: String
    /// Длительность, как в плеере YouTube.
    public let seconds: Int?
    /// Широкая обложка без чёрных полос.
    public let thumbnail: URL?
    /// С какого возраста можно смотреть. Если ограничения нет, это 0.
    public let ageLimit: Int
    /// `not_live`, `was_live`, `is_live`, `is_upcoming` или `post_live`.
    public let liveStatus: String?
    /// `public`, `unlisted`, `needs_auth`, `subscriber_only`, `premium_only` или `private`.
    public let availability: String?
    public let formats: [YtDlpFormat]
    /// Ответ целиком. По нему yt-dlp скачает видео без нового запроса к YouTube.
    /// Внутри есть адрес человека в интернете, поэтому показывать и надолго сохранять его нельзя.
    public let json: Data

    /// Эфир идёт, ещё не начался или только что закончился, и его запись не готова. Скачивать пока нечего.
    public var isUnfinishedBroadcast: Bool {
        ["is_live", "is_upcoming", "post_live"].contains(liveStatus)
    }

    /// Бросает `YtDlpFailure`, если это не сведения о видео.
    public init(json: Data) throws {
        guard let fields = try? JSONDecoder().decode(LooseFields.self, from: json),
              let videoID = fields.text("id"), !videoID.isEmpty
        else {
            let beginning = String(decoding: json.prefix(100), as: UTF8.self)
            throw YtDlpFailure(exitCode: 0, message: "Unexpected answer: \(beginning)")
        }
        let title = Self.tidy(fields.text("title") ?? "")

        self.videoID = videoID
        self.title = title.isEmpty ? videoID : title
        thumbnail = Self.cover(fields.objects("thumbnails")) ?? fields.text("thumbnail").flatMap(URL.init(string:))
        ageLimit = fields.whole("age_limit") ?? 0
        liveStatus = fields.text("live_status")
        availability = fields.text("availability")
        formats = fields.objects("formats").compactMap(YtDlpFormat.init)
        seconds = Self.seconds(duration: fields.number("duration"), formats: formats)
        self.json = json
    }

    /// Одиночные особые пробелы остаются: в японских названиях широкий пробел стоит нарочно.
    private static func tidy(_ title: String) -> String {
        title.replacing(#/\s{2,}|\t|\R/#, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Самая маленькая из широких картинок, которой хватит на карточку в окне, а если такой нет, самая большая.
    ///
    /// Размер указан только у картинок, которые точно есть: остальные адреса yt-dlp придумывает наугад.
    private static func cover(_ images: [LooseFields]) -> URL? {
        let wide = images.compactMap { image -> (url: URL, width: Double)? in
            guard let url = image.text("url").flatMap(URL.init(string:)),
                  let width = image.number("width"), let height = image.number("height"),
                  // Чёрные полосы бывают у картинок 4:3.
                  abs(width / height - 16 / 9) < 0.05
            else { return nil }
            return (url, width)
        }
        return (wide.filter { $0.width >= 640 }.min { $0.width < $1.width } ?? wide.max { $0.width < $1.width })?.url
    }

    /// Поле `duration` у части роликов на секунду больше, чем в плеере. Плеер показывает длительность звука
    /// без дробной части, а у разных дорожек она отличается, поэтому берётся та, которую он играет: оригинал в Opus.
    private static func seconds(duration: Double?, formats: [YtDlpFormat]) -> Int? {
        func rank(_ format: YtDlpFormat) -> (Int, Int, Int, Double) {
            let isSound = format.videoCodec == nil && format.audioCodec != nil
            return (
                isSound ? 1 : 0, format.languagePreference ?? -1, format.audioCodec == "opus" ? 1 : 0,
                format.bitrate ?? 0
            )
        }

        let played = formats.filter { $0.milliseconds != nil }.max { rank($0) < rank($1) }
        let exact = played?.milliseconds.map { $0 / 1000 }
        guard let duration else { return exact.flatMap { Int(exactly: $0.rounded(.down)) } }
        // Если расхождение больше секунды, посчитано что-то не то.
        let seconds = exact.flatMap { abs($0 - duration) <= 1 ? $0 : nil } ?? duration
        return Int(exactly: seconds.rounded(.down))
    }
}
