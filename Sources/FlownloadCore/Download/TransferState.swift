import Foundation

/// Строка, которую yt-dlp печатает по просьбе приложения: начал качать файл, качает его или закончил.
struct TransferReport: Decodable {
    struct Progress: Decodable {
        let downloadedBytes: Double?
        let totalBytes: Double?
        let totalBytesEstimate: Double?
    }

    /// Номер формата.
    let id: String
    let progress: Progress?
    /// Где лежит готовый файл.
    let file: String?

    /// Параметры, с которыми yt-dlp печатает такие строки.
    static let arguments = [
        "--quiet", "--newline", "--progress", "--progress-delta", "0.3", "--progress-template",
        #"download:{"id": %(info.format_id)j, "progress": %(progress.{downloaded_bytes,total_bytes,total_bytes_estimate})j}"#,
        "--print", #"before_dl:{"id": %(format_id)j}"#,
        "--print", #"after_move:{"id": %(format_id)j, "file": %(filepath)j}"#,
    ]

    /// Пусто, если это какая-то другая строка.
    init?(_ line: String) {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let report = try? decoder.decode(Self.self, from: Data(line.utf8)) else { return nil }
        self = report
    }
}

/// Складывает картинку и звук в один процент и следит, приходит ли что-то новое.
struct TransferState {
    private struct File {
        var done = 0.0
        var total = 0.0
        var path: String?
    }

    /// После загрузки файлы ещё нужно соединить, поэтому дальше этого процент пока не идёт.
    static let limit = 0.99

    /// Сколько байт скачано. Не уменьшается, даже когда ссылки обновились.
    private(set) var downloaded = 0.0
    private var files: [String: File] = [:]
    private var fraction = 0.0
    private var remaining = RemainingTime()
    /// Когда пришла последняя новость. Пусто, пока yt-dlp не начал качать.
    private var lastNews: Double?

    /// Начинает новый заход. Номера форматов в нём могут быть другими, а процент продолжается с прежнего места.
    /// - Parameter sizes: размеры файлов по номерам форматов, если YouTube их назвал.
    mutating func begin(sizes: [String: Int64]) {
        files = sizes.mapValues { File(total: Double($0)) }
        lastNews = nil
    }

    /// - Parameter now: время в секундах по часам, которые стоят, пока Mac спит
    /// - Returns: ход загрузки, если строка была о нём
    mutating func read(_ report: TransferReport, now: Double) -> DownloadProgress? {
        lastNews = now
        var file = files[report.id] ?? File()
        file.path = report.file
        if let progress = report.progress {
            // О файле, который уже скачан, yt-dlp сообщает только размер.
            file.done = progress.downloadedBytes ?? progress.totalBytes ?? file.done
            file.total = max(file.done, progress.totalBytes ?? progress.totalBytesEstimate ?? file.total)
        }
        files[report.id] = file
        guard report.progress != nil else { return nil }

        let done = files.values.reduce(0) { $0 + $1.done }
        let total = files.values.reduce(0) { $0 + $1.total }
        downloaded = max(downloaded, done)
        if total > 0 { fraction = max(fraction, done / total) }
        let left = remaining.update(fraction: fraction, now: now)
        return DownloadProgress(stage: .downloading, fraction: min(fraction, Self.limit), secondsLeft: left.map { max(1, $0) })
    }

    /// Сколько секунд нет ничего нового.
    func silence(now: Double) -> Double {
        lastNews.map { now - $0 } ?? 0
    }

    /// Готовые файлы в том же порядке. Пусто, если хотя бы одного нет.
    func paths(of formats: [YtDlpFormat]) -> [String]? {
        let paths = formats.compactMap { files[$0.id]?.path }
        return paths.count == formats.count ? paths : nil
    }
}
