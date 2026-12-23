import Foundation

/// Ссылка на одно видео YouTube.
public struct VideoLink: Equatable, Hashable, Sendable {
    /// Код видео из 11 знаков, например «SkVqJ1SGeL0». Может начинаться с дефиса.
    public let videoID: String

    public init(videoID: String) {
        self.videoID = videoID
    }

    /// Адрес видео без времени начала и плейлиста.
    public var url: URL {
        URL(string: "https://www.youtube.com/watch?v=\(videoID)")!
    }
}
