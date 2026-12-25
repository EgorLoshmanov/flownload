import FlownloadCore
import Foundation
import Observation

/// Всё, что происходит в окне: ссылка, сведения о видео, выбор качества, загрузка и ошибки.
///
/// О SwiftUI модель ничего не знает, а наружу обращается только через `ScreenServices`.
@Observable
public final class ScreenModel {
    /// Что сейчас показывает окно.
    public enum Stage: Equatable {
        /// Ждёт ссылку.
        case start
        /// Получает сведения о видео.
        case lookingUp(VideoLink)
        /// Показывает карточку видео и ждёт, пока человек выберет, что скачать.
        case choosing(VideoDetails)
        /// Скачивает или преобразует. Пока служба не сообщила о ходе загрузки, он пуст.
        case downloading(DownloadRequest, DownloadProgress?)
        /// Файл готов.
        case finished(DownloadRequest, file: URL)
        /// Что-то пошло не так.
        case failed(Failure)
    }

    /// Что пошло не так и на каком шаге.
    public struct Failure: Equatable {
        public enum Step: Equatable {
            case readingLink
            case lookingUp(VideoLink)
            case downloading(DownloadRequest)
        }

        public let problem: Problem
        public let message: ProblemMessage
        public let step: Step

        /// Есть ли смысл повторить то же самое, ничего не меняя.
        public var canRetry: Bool { step != .readingLink && problem.canPassByItself }
    }

    public private(set) var stage = Stage.start
    /// Текст в поле для ссылки.
    public private(set) var linkText = ""
    /// Сколько раз приложение ответило, что ссылка не подходит. Растёт, даже если сообщение осталось прежним.
    public private(set) var wrongLinks = 0

    /// Стоит ли галочка «Преобразовать для QuickTime». Действует, только пока она видна.
    public var convertsForQuickTime = false
    /// Папка, в которую попадёт файл.
    public private(set) var folder: URL

    private var chosenSound = SoundChoice.withSound
    private var chosenQuality: QualityOption.ID?

    /// Вышедшая новая версия приложения, пока человек не закрыл сообщение о ней.
    public private(set) var newRelease: AppRelease?
    /// Показывает ли окно напоминание о правах вместо всего остального.
    public private(set) var showsRightsReminder: Bool

    @ObservationIgnored private let services: ScreenServices
    /// Ссылка, на которую окно уже ответило. Если текст в поле другой, Enter сначала прочитает его.
    @ObservationIgnored private var answeredText = ""
    /// Номер последнего начатого дела. Ответ на дело с другим номером опоздал, и окно его не замечает.
    @ObservationIgnored private var attempt = 0
    /// Последнее начатое дело. Оно заканчивается, только когда за собой убрали и все предыдущие.
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var isShuttingDown = false

    public init(services: ScreenServices) {
        self.services = services
        folder = services.folder()
        showsRightsReminder = !services.wasRightsReminderShown()
    }

    /// Окно появилось на экране.
    public func start() {
        guard !hasStarted else { return }
        hasStarted = true
        // Отмечаем сразу, а не после «Понятно»: иначе напоминание появилось бы снова у того, кто просто закрыл окно.
        if showsRightsReminder { services.rememberRightsReminder() }
        Task { newRelease = await services.newRelease() }
    }

    /// Человек нажал Enter: это то же, что главная кнопка на экране.
    /// Но если текст в поле изменился, сначала нужно узнать, что это за видео.
    public func confirm() {
        if showsRightsReminder { return hideRightsReminder() }
        if linkText != answeredText { return paste(linkText) }
        switch stage {
        case .start: paste(linkText)
        case .choosing: download()
        case .finished: showInFinder()
        case .failed: retry()
        case .lookingUp, .downloading: break
        }
    }

    /// Видео, о котором сейчас идёт речь на экране.
    public var video: VideoDetails? {
        switch stage {
        case .start, .lookingUp: nil
        case .choosing(let video): video
        case .downloading(let request, _), .finished(let request, _): request.video
        case .failed(let failure):
            if case .downloading(let request) = failure.step { request.video } else { nil }
        }
    }

    /// Можно ли сейчас вставить ссылку. Пока идёт загрузка, нельзя: видео скачиваются по одному (признак 4.4).
    public var acceptsLink: Bool {
        if case .downloading = stage { false } else { !showsRightsReminder && !isShuttingDown }
    }

    // MARK: Ссылка

    /// Человек нажал «Вставить» или Cmd+V. Подходящая ссылка сразу запрашивает сведения о видео.
    public func paste(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard acceptsLink, !text.isEmpty else { return }
        do {
            let link = try services.readLink(text)
            // Если ссылку скопировали вместе с другим текстом, в поле остаётся только она.
            linkText = text.contains(where: \.isWhitespace) ? link.url.absoluteString : text
            answeredText = linkText
            lookUp(link)
        } catch {
            linkText = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            answeredText = linkText
            wrongLinks += 1
            fail(error, at: .readingLink)
        }
    }

    /// Человек изменил текст в поле. Набранная вручную ссылка ждёт Enter, а вставленная сразу запрашивает сведения.
    public func editLink(_ text: String) {
        guard acceptsLink, text != linkText else { return }
        let old = linkText
        linkText = text

        let start = text.commonPrefix(with: old).count
        let end = min(String(text.reversed()).commonPrefix(with: String(old.reversed())).count, min(text.count, old.count) - start)
        let isTyped = text.count - start - end <= 1
        if isTyped { return }

        // Новую ссылку могли вставить рядом с прежней, поэтому сначала смотрим только на добавленное.
        var pasted: [Substring] = [text[...]]
        if text.hasSuffix(old) { pasted.insert(text.dropLast(old.count), at: 0) }
        if text.hasPrefix(old) { pasted.insert(text.dropFirst(old.count), at: 0) }
        if let link = pasted.first(where: containsLink) {
            paste(String(link))
        } else if start + end == 0 {
            paste(text)
        }
    }

    /// Есть ли в тексте ссылка, пусть даже неподходящая.
    private func containsLink(_ text: Substring) -> Bool {
        do {
            _ = try services.readLink(String(text))
            return true
        } catch {
            return error as? Problem != .noLink
        }
    }

    // MARK: Сведения о видео

    private func lookUp(_ link: VideoLink) {
        let previous = work
        let attempt = beginAttempt()
        stage = .lookingUp(link)
        work = Task {
            do {
                let video = try await services.video.details(for: link)
                if attempt == self.attempt { show(video) }
            } catch is CancellationError {
                if attempt == self.attempt { stage = .start }
            } catch {
                if attempt == self.attempt { fail(error, at: .lookingUp(link)) }
            }
            await previous?.value
        }
    }

    private func show(_ video: VideoDetails) {
        stage = .choosing(video)
        chosenSound = availableSounds.first ?? .withSound
        chosenQuality = video.qualities.last?.id
        quality = video.preselected
        convertsForQuickTime = false
        folder = services.folder()
    }

    /// Прекращает прежнее дело и возвращает номер нового.
    private func beginAttempt() -> Int {
        work?.cancel()
        attempt += 1
        return attempt
    }

    /// Человек нажал «Отменить». Служба ещё может убирать за собой, но окно уже отвечает.
    public func cancel() {
        switch stage {
        case .lookingUp:
            _ = beginAttempt()
            stage = .start
        case .downloading(let request, _):
            _ = beginAttempt()
            stage = .choosing(request.video)
        case .start, .choosing, .finished, .failed:
            break
        }
    }

    // MARK: Выбор

    /// Что можно сохранить из этого видео. Если звука в нём нет, остаётся только картинка.
    public var availableSounds: [SoundChoice] {
        guard let video else { return [] }
        return SoundChoice.allCases.filter { sound in
            (sound == .withoutSound || video.audioFormatID != nil) && (sound == .soundOnly || !video.qualities.isEmpty)
        }
    }

    public var sound: SoundChoice {
        get { chosenSound }
        set { if availableSounds.contains(newValue) { chosenSound = newValue } }
    }

    /// Выбранное качество. Снять выбор нельзя, можно только выбрать другое.
    public var quality: QualityOption.ID? {
        get { chosenQuality }
        set { if video?.qualities.contains(where: { $0.id == newValue }) == true { chosenQuality = newValue } }
    }

    /// Качество, в котором сохранится картинка. Пусто, если сохраняется только звук.
    public var selectedQuality: QualityOption? {
        sound == .soundOnly ? nil : video?.qualities.first { $0.id == quality }
    }

    /// QuickTime не откроет такой файл: нужны предупреждение о VLC и галочка «Преобразовать для QuickTime».
    public var needsVLC: Bool {
        selectedQuality?.opensInQuickTime == false
    }

    public var canDownload: Bool {
        guard case .choosing = stage, !isShuttingDown else { return false }
        return availableSounds.contains(sound)
    }

    /// Примерный размер файла в указанном качестве с выбранным звуком.
    public func bytes(for quality: QualityOption?) -> Int64? {
        video?.bytes(quality: quality, sound: sound)
    }

    /// Человек нажал «Изменить…» рядом с папкой.
    public func changeFolder() async {
        guard let chosen = await services.askForFolder(folder) else { return }
        services.rememberFolder(chosen)
        folder = chosen
    }

    // MARK: Загрузка

    /// Человек нажал «Скачать».
    public func download() {
        guard canDownload, let video else { return }
        run(DownloadRequest(
            video: video, quality: selectedQuality, sound: sound,
            convertForQuickTime: needsVLC && convertsForQuickTime, folder: folder
        ))
    }

    private func run(_ request: DownloadRequest) {
        let previous = work
        let attempt = beginAttempt()
        stage = .downloading(request, nil)
        work = Task {
            // Отменённая загрузка ещё может убирать за собой, а две сразу идти не должны.
            await previous?.value
            guard attempt == self.attempt else { return }
            do {
                let file = try await services.video.download(request) { progress in
                    Task { @MainActor in self.show(progress, of: attempt) }
                }
                if attempt == self.attempt { stage = .finished(request, file: file) }
            } catch is CancellationError {
                if attempt == self.attempt { stage = .choosing(request.video) }
            } catch {
                if attempt == self.attempt { fail(error, at: .downloading(request)) }
            }
        }
    }

    /// Сообщения о ходе загрузки приходят из другого потока и могут опоздать.
    /// Поэтому этап не возвращается к прошлому, а проценты внутри этапа не уменьшаются (признак 4.2).
    private func show(_ progress: DownloadProgress, of attempt: Int) {
        guard attempt == self.attempt, case .downloading(let request, let shown) = stage else { return }
        if shown?.stage == .converting, progress.stage == .downloading { return }
        var progress = progress
        progress.fraction = progress.fraction.isNaN ? 0 : min(max(progress.fraction, 0), 1)
        if let shown, shown.stage == progress.stage { progress.fraction = max(progress.fraction, shown.fraction) }
        stage = .downloading(request, progress)
    }

    /// Возвращает к карточке, чтобы скачать это же видео в другом качестве или в другую папку.
    public func chooseAgain() {
        switch stage {
        case .finished, .failed: if let video { stage = .choosing(video) }
        case .start, .lookingUp, .choosing, .downloading: break
        }
    }

    public func showInFinder() {
        if case .finished(_, let file) = stage { services.showInFinder(file) }
    }

    /// Отменяет всё, что идёт, и ждёт, пока служба остановит программы и уберёт временные файлы (признак 4.3).
    /// Вызывается перед закрытием приложения, после этого ничего нового не начинается.
    public func shutDown() async {
        isShuttingDown = true
        cancel()
        await work?.value
    }

    // MARK: Ошибки

    private func fail(_ error: any Error, at step: Failure.Step) {
        let problem = error as? Problem ?? .unexpected(details: String(describing: error))
        stage = .failed(Failure(problem: problem, message: services.message(problem), step: step))
    }

    /// Человек нажал «Повторить».
    public func retry() {
        guard case .failed(let failure) = stage, failure.canRetry, !isShuttingDown else { return }
        switch failure.step {
        case .readingLink: break
        case .lookingUp(let link): lookUp(link)
        case .downloading(let request): run(request)
        }
    }

    // MARK: Напоминание о правах и новая версия

    public func hideRightsReminder() {
        showsRightsReminder = false
    }

    public func openReleasePage() {
        if let newRelease { services.openPage(newRelease.page) }
    }

    public func hideRelease() {
        newRelease = nil
    }
}

private extension Problem {
    /// Может ли препятствие исчезнуть, пока ссылка остаётся той же: вернётся интернет, закончится эфир, освободится место.
    var canPassByItself: Bool {
        switch self {
        case .live, .noInternet, .diskFull, .folderUnavailable, .botCheck, .unexpected: true
        case .noLink, .otherSite, .playlist, .notVideo: false
        case .unavailable, .privateVideo, .ageRestricted, .membersOnly, .paid, .blockedInCountry: false
        }
    }
}
