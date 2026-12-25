import FlownloadCore
import Foundation
import Testing

/// Формат для короткого придуманного ответа. Поля названы так же, как в ответе yt-dlp.
struct MadeUpFormat: Encodable, Sendable, CustomTestStringConvertible {
    var formatId: String
    var formatNote: String?
    var `protocol`: String? = "https"
    var hasDrm = false
    var vcodec: String? = "none"
    var acodec: String? = "none"
    var width: Double?
    var height: Double?
    var fps: Double?
    var dynamicRange: String?
    var filesize: Int?
    var filesizeApprox: Int?
    var tbr: Double?
    var languagePreference: Int?

    /// Картинка без звука.
    static func picture(
        _ id: String, _ label: String?, _ codec: String = "avc1.640028",
        width: Double? = 1920, height: Double? = 1080, kbps: Double = 1000
    ) -> Self {
        Self(
            formatId: id, formatNote: label, vcodec: codec, width: width, height: height, fps: 30, dynamicRange: "SDR",
            tbr: kbps, languagePreference: -1
        )
    }

    /// Звук без картинки.
    static func sound(
        _ id: String, _ codec: String = "mp4a.40.2", kbps: Double = 129, preference: Int? = -1
    ) -> Self {
        Self(formatId: id, formatNote: "medium", acodec: codec, tbr: kbps, languagePreference: preference)
    }

    func with(_ change: (inout Self) -> Void) -> Self {
        var copy = self
        change(&copy)
        return copy
    }

    var testDescription: String {
        "\(formatId) \(formatNote ?? "без подписи") \(vcodec ?? "?") \(acodec ?? "?") \(`protocol` ?? "?")\(hasDrm ? " DRM" : "")"
    }
}

extension YtDlpAnswer {
    init(_ formats: [MadeUpFormat]) throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let list = String(decoding: try encoder.encode(formats), as: UTF8.self)
        try self.init(json: Data(#"{"id": "SkVqJ1SGeL0", "title": "Видео", "formats": \#(list)}"#.utf8))
    }
}

extension VideoDetails {
    /// Карточка из придуманного ответа.
    init(_ formats: [MadeUpFormat]) throws {
        self.init(link: VideoLink(videoID: "SkVqJ1SGeL0"), answer: try YtDlpAnswer(formats))
    }

    init(_ formats: MadeUpFormat...) throws {
        try self.init(formats)
    }
}
