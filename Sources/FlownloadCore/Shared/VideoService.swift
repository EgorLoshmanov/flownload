import Foundation

/// Что скачать и куда.
public struct DownloadRequest: Equatable, Sendable {
    public var video: VideoDetails
    /// Выбранное качество. Пусто, если нужен только звук.
    public var quality: QualityOption?
    public var sound: SoundChoice
    /// Стоит ли галочка «Преобразовать для QuickTime».
    public var convertForQuickTime: Bool
    public var folder: URL

    public init(video: VideoDetails, quality: QualityOption?, sound: SoundChoice, convertForQuickTime: Bool, folder: URL) {
        self.video = video
        self.quality = quality
        self.sound = sound
        self.convertForQuickTime = convertForQuickTime
        self.folder = folder
    }
}

/// Насколько продвинулась загрузка или преобразование.
public struct DownloadProgress: Equatable, Sendable {
    public enum Stage: Equatable, Sendable {
        case downloading
        case converting
    }

    public var stage: Stage
    /// От 0 до 1, внутри одного этапа не уменьшается.
    public var fraction: Double
    public var secondsLeft: Int?

    public init(stage: Stage, fraction: Double, secondsLeft: Int?) {
        self.stage = stage
        self.fraction = fraction
        self.secondsLeft = secondsLeft
    }
}

/// Всё, что окну нужно от остальной части приложения, чтобы показать видео и скачать его.
public protocol VideoService: Sendable {
    /// Узнаёт название, длительность и качества. При ошибке бросает `Problem`.
    func details(for link: VideoLink) async throws -> VideoDetails

    /// Скачивает видео и возвращает готовый файл. При ошибке бросает `Problem`.
    ///
    /// Чтобы отменить загрузку, отмените задачу, в которой вызвана функция. Она бросит `CancellationError`,
    /// но только когда все программы остановлены, а временные файлы убраны.
    func download(_ request: DownloadRequest, onProgress: @escaping @Sendable (DownloadProgress) -> Void) async throws -> URL
}
