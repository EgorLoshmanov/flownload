@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Формат из ответа yt-dlp и файл, который за ним стоит.
struct ServedFormat: Sendable {
    let id: String
    /// Подпись качества. У звука её нет.
    var label: String?
    /// Файл из samples/download.
    let sample: String
    var language: String?
    /// 10 — оригинальная озвучка, −1 — единственная или переведённая.
    var preference = -1
    /// Размер, который называет YouTube. Если пусто, он не назван.
    var declaredBytes: Int?

    static let fullHD = ServedFormat(id: "137", label: "1080p", sample: "137.mp4")
    static let fullHDInVP9 = ServedFormat(id: "248", label: "1080p", sample: "313.webm")
    static let fourK = ServedFormat(id: "313", label: "2160p", sample: "313.webm")
    static let aac = ServedFormat(id: "140", sample: "140.m4a")
    static let opus = ServedFormat(id: "251", sample: "251.webm")

    private init(id: String, label: String? = nil, sample: String) {
        self.id = id
        self.label = label
        self.sample = sample
        declaredBytes = content.count
    }

    var url: URL { ProjectPaths.root.appending(path: "samples/download/\(sample)") }

    /// Сколько пустых байт дописать в конец. На картинку и звук они не влияют, а файл становится больше.
    private(set) var padding = 0

    var content: Data {
        let file = try! Data(contentsOf: url)
        guard padding > 0 else { return file }
        // Так в MP4 выглядит пустое место: длина, слово free и нули.
        return file + withUnsafeBytes(of: UInt32(padding).bigEndian, Array.init) + Data("free".utf8) + Data(count: padding - 8)
    }

    /// Такой же файл, но больше на столько байт. Работает только с MP4.
    func padded(by bytes: Int) -> Self {
        var copy = self
        copy.padding = bytes
        copy.declaredBytes = copy.content.count
        return copy
    }

    func dubbed(as id: String, _ language: String, preference: Int) -> Self {
        var copy = Self(id: id, sample: sample)
        copy.language = language
        copy.preference = preference
        return copy
    }

    func declaring(_ bytes: Int?) -> Self {
        var copy = self
        copy.declaredBytes = bytes
        return copy
    }

    /// То, что пришлёт yt-dlp. Вместо `ANSWER` подставится номер ответа.
    func fields(from server: URL) -> [String: Any] {
        let codec = ["137.mp4": "avc1.640028", "313.webm": "vp9", "140.m4a": "mp4a.40.2", "251.webm": "opus"][sample]!
        var fields: [String: Any] = [
            "format_id": id, "format_note": label ?? "medium", "ext": url.pathExtension, "protocol": "https",
            "vcodec": label == nil ? "none" : codec, "acodec": label == nil ? codec : "none", "tbr": 100,
            "language_preference": preference, "url": "\(server.absoluteString)/ANSWER/\(id)",
            "downloader_options": ["http_chunk_size": 10_485_760],
        ]
        fields["language"] = language
        fields["filesize"] = declaredBytes
        return fields
    }
}

/// Загрузка без YouTube: yt-dlp и ffmpeg настоящие, а сведения о видео и сами файлы отдаёт этот компьютер.
final class DownloadStand: Sendable {
    let temporary = try! TemporaryFolder()
    let server: VideoServer
    let programs: RealPrograms
    let downloader: VideoDownloader
    let workFolders: WorkFolders
    /// Сюда сохраняются готовые файлы.
    let folder: URL
    let link = VideoLink(videoID: "SkVqJ1SGeL0")
    static let title = "Видео: 100% / тест"

    /// - Parameters:
    ///   - next: форматы, которые придут, если спросить о видео ещё раз. По умолчанию те же.
    ///   - folder: куда сохранять. По умолчанию новая папка на системном диске.
    ///   - question: что делает yt-dlp, прежде чем ответить на вопрос о видео. В `$number` номер вопроса.
    ///   - ffmpeg: сценарий вместо ffmpeg. В `$FFMPEG` путь к настоящему, а в `$out` файл, который нужно записать.
    ///   - silence: сколько секунд без новых данных загрузка терпит. По умолчанию долго, чтобы занятый компьютер не мешал.
    init(
        _ formats: [ServedFormat], next: [ServedFormat]? = nil, folder: URL? = nil,
        question: String = "", ffmpeg: String? = nil, silence: Double = 30,
        rule: @escaping VideoServer.Rule = { _, _ in .data }
    ) async throws {
        let place = temporary.url
        let contents = (formats + (next ?? [])).map { ($0.id, $0.content) }
        let server = try await VideoServer(files: Dictionary(contents) { $1 }, rule: rule)
        self.server = server

        for (name, formats) in [("answer-1.json", formats), ("answer.json", next ?? formats)] {
            let answer: [String: Any] = [
                "id": "VIDEO", "title": Self.title, "duration": 2, "extractor": "youtube", "extractor_key": "Youtube",
                "webpage_url": link.url.absoluteString, "formats": formats.map { $0.fields(from: server.url) },
            ]
            try JSONSerialization.data(withJSONObject: answer, options: .withoutEscapingSlashes).write(to: place.appending(path: name))
        }
        // Первый параметр — настоящий yt-dlp. Всё, что идёт в интернет, упрётся в закрытый порт.
        // Запускает сценарий bash: каждую новую программу macOS сначала проверяет, а их здесь и так много.
        let launcher = try temporary.makeProgram(named: "launcher", script: """
            cd '\(place.path)'
            export https_proxy=http://127.0.0.1:1
            [[ " $* " == *" -J "* ]] || exec "$@"
            address="${@: -1}"
            echo "$address" >> questions
            number=$(($(wc -l < questions)))
            \(question)
            [ -e answer-$number.json ] && file=answer-$number.json || file=answer.json
            sed "s|/ANSWER/|/$number/|g; s|\"VIDEO\"|\"${address: -11}\"|" $file
            """)
        programs = try RealPrograms(in: temporary, launcher: "/bin/bash '\(launcher.path)'")

        let realFFmpeg = ProjectPaths.helpers.appending(path: "ffmpeg")
        let ffmpegPlace = place.appending(path: "ffmpeg")
        if let ffmpeg {
            _ = try temporary.makeProgram(named: "ffmpeg", script: """
                FFMPEG='\(realFFmpeg.path)'
                out="${@: -1}"
                cd '\(place.path)'
                \(ffmpeg)
                """)
        } else {
            try FileManager.default.createSymbolicLink(at: ffmpegPlace, withDestinationURL: realFFmpeg)
        }

        self.folder = folder ?? place.appending(path: "Видео")
        if folder == nil { try FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: false) }
        let defaults = UserDefaults(suiteName: place.appending(path: "settings").path)!
        workFolders = WorkFolders(defaults: defaults)
        var downloader = VideoDownloader(ytDlp: programs.ytDlp, ffmpeg: FFmpeg(program: ffmpegPlace), workFolders: workFolders)
        downloader.silence = silence
        downloader.pause = 0.3
        self.downloader = downloader
    }

    /// Узнаёт о видео всё, как окно, и просит скачать его в этом качестве.
    func request(_ quality: String?, _ sound: SoundChoice = .withSound, convert: Bool = false) async throws -> DownloadRequest {
        let video = try await downloader.details(for: link)
        return DownloadRequest(
            video: video, quality: video.qualities.first { $0.label == quality }, sound: sound,
            convertForQuickTime: convert, folder: folder
        )
    }

    /// То же и сразу скачивает.
    func download(_ quality: String?, _ sound: SoundChoice = .withSound, convert: Bool = false) async throws -> URL {
        try await downloader.download(request(quality, sound, convert: convert)) { _ in }
    }

    /// О каких видео спрашивали yt-dlp, по порядку.
    var questions: [String] {
        (try? temporary.lines(of: "questions")) ?? []
    }

    /// Всё, что лежит в папке человека, вместе со скрытыми файлами. Служебная папка macOS не в счёт.
    var saved: [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0 != ".TemporaryItems" }.sorted()
    }

    /// Проверяет, что загрузка убрала за собой: нет ни временных папок, ни работающих программ.
    ///
    /// - Parameter work: временная папка загрузки, если тест успел её заметить.
    func expectNothingLeft(work: String? = nil, _ location: SourceLocation = #_sourceLocation) async throws {
        #expect(workFolders.unfinished == [], sourceLocation: location)
        if let work { #expect(!FileManager.default.fileExists(atPath: work), sourceLocation: location) }
        #expect(try await stops(programs.running), sourceLocation: location)
    }
}

/// Ждёт, пока условие не выполнится. Если этого не случится, тест остановится по времени.
func wait(until isReady: () async throws -> Bool) async throws {
    while try await !isReady() { try await Task.sleep(for: .milliseconds(10)) }
}

/// Контрольные суммы сжатых кусочков картинки или звука. AVFoundation не читает VP9 и Opus, поэтому помогает ffprobe.
func packets(_ stream: String, of file: URL) async throws -> [Substring] {
    let ffprobe = ExternalProgram(url: ProjectPaths.helpers.appending(path: "ffprobe"))
    let outcome = try await ffprobe.run([
        "-v", "error", "-select_streams", stream, "-show_entries", "packet=data_hash", "-show_data_hash", "md5",
        "-of", "csv=p=0", file.path,
    ])
    let packets = outcome.output.split(separator: "\n")
    try #require(packets.count > 50, "\(outcome.errors)")
    return packets
}

extension Trait where Self == ConditionTrait {
    /// Тесту нужны настоящие yt-dlp и ffmpeg.
    static var needsDownloadPrograms: Self { .needs("yt-dlp/yt-dlp_macos", "deno", "ffmpeg", "ffprobe") }
}
