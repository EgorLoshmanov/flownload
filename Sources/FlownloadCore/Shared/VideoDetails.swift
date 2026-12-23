import Foundation

/// Что сохранить: картинку со звуком, только картинку или только звук.
public enum SoundChoice: String, CaseIterable, Sendable {
    case withSound
    case withoutSound
    case soundOnly
}

/// Одна строка в списке качеств.
public struct QualityOption: Identifiable, Equatable, Hashable, Sendable {
    /// Подпись как в меню YouTube, например «1080p60».
    public var label: String
    /// Число строк из подписи: 1080 и для обычного видео, и для вертикального.
    public var lines: Int
    /// Номер формата, который нужно попросить у yt-dlp.
    public var videoFormatID: String
    /// Размер картинки без звука.
    public var videoBytes: Int64?
    /// Откроет ли QuickTime готовый файл. Если это не обещано, окно предупреждает о VLC и предлагает галочку.
    /// До 1080p включительно это всегда так: редкий неподходящий формат служба преобразует сама, без вопроса.
    public var opensInQuickTime: Bool

    public var id: String { label }

    public init(label: String, lines: Int, videoFormatID: String, videoBytes: Int64?, opensInQuickTime: Bool) {
        self.label = label
        self.lines = lines
        self.videoFormatID = videoFormatID
        self.videoBytes = videoBytes
        self.opensInQuickTime = opensInQuickTime
    }
}

/// Всё, что приложение узнало о видео.
public struct VideoDetails: Equatable, Sendable {
    public var link: VideoLink
    public var title: String
    public var seconds: Int?
    public var thumbnail: URL?
    /// Качества от худшего к лучшему.
    public var qualities: [QualityOption]
    /// Качество, выбранное заранее.
    public var preselected: QualityOption.ID?
    /// Номер формата оригинальной звуковой дорожки. Пусто, если звука у видео нет.
    public var audioFormatID: String?
    public var audioBytes: Int64?

    public init(
        link: VideoLink, title: String, seconds: Int?, thumbnail: URL?,
        qualities: [QualityOption], preselected: QualityOption.ID?,
        audioFormatID: String?, audioBytes: Int64?
    ) {
        self.link = link
        self.title = title
        self.seconds = seconds
        self.thumbnail = thumbnail
        self.qualities = qualities
        self.preselected = preselected
        self.audioFormatID = audioFormatID
        self.audioBytes = audioBytes
    }

    /// Примерный размер файла для выбранного качества и звука. Пусто, если YouTube его не сообщил.
    public func bytes(quality: QualityOption?, sound: SoundChoice) -> Int64? {
        switch sound {
        case .withSound:
            guard let video = quality?.videoBytes, let audio = audioBytes else { return nil }
            return video + audio
        case .withoutSound:
            return quality?.videoBytes
        case .soundOnly:
            return audioBytes
        }
    }
}
