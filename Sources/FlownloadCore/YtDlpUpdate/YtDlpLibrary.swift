import Foundation

/// Где лежит yt-dlp: внутри приложения или скачанный позже.
public final class YtDlpLibrary: Sendable {
    let source: YtDlpSource
    let updating = SharedWork<YtDlpUpdateResult>()
    private let bundled: URL
    private let updates: URL

    /// - Parameters:
    ///   - bundled: папка yt-dlp внутри приложения. В ней `yt-dlp_macos`, `_internal` и `version.txt` с номером версии.
    ///   - updates: папка приложения, куда складываются скачанные версии.
    public convenience init(bundled: URL, updates: URL) {
        self.init(bundled: bundled, updates: updates, source: YtDlpSource())
    }

    /// Только для тестов: приложению этот способ не виден.
    init(bundled: URL, updates: URL, source: YtDlpSource) {
        self.bundled = bundled
        self.updates = updates
        self.source = source
    }

    /// Самая новая исправная версия. Спрашивается перед каждым запуском yt-dlp, поэтому отвечает сразу.
    public func program() -> URL {
        current.program
    }

    /// Проверяет, вышла ли новая версия, и ставит её. Ошибки наружу не бросает: приложение работает с прежней версией.
    ///
    /// Чтобы остановить обновление, отмените задачу, в которой вызвана функция. К её возвращению всё остановлено и убрано.
    /// Если обновление уже идёт, новый вызов дождётся его результата.
    @discardableResult
    public func update() async -> YtDlpUpdateResult {
        await updating.result { await self.installLatest() } ?? .cancelled
    }

    /// Убирает прежние версии и недокачанное. Вызывается при запуске приложения, до обновления и до первой загрузки.
    public func removeLeftovers() {
        let current = current
        // Прежней версией может пользоваться загрузка во второй открытой копии приложения. Тогда её уберёт следующий запуск.
        for copy in downloaded where copy.folder != current.folder && !copy.isRunning {
            try? FileManager.default.removeItem(at: copy.folder)
        }
        for name in names where name.hasPrefix(YtDlpInstallation.unfinishedPrefix) {
            try? FileManager.default.removeItem(at: updates.appending(path: name))
        }
    }

    private func installLatest() async -> YtDlpUpdateResult {
        do {
            let latest = try await source.releases.latest(of: "yt-dlp/yt-dlp").version
            guard let version = VersionNumber(latest) else { throw YtDlpUpdateFailure(reason: "strange version \(latest)") }
            guard version > current.version else { return .upToDate }
            try await YtDlpInstallation(of: latest, version: version, from: source, to: updates).run()
            return .installed(version: latest)
        } catch {
            return Task.isCancelled ? .cancelled : .failed(reason: YtDlpUpdateFailure(error).reason)
        }
    }

    // MARK: Что лежит на диске

    /// Из одинаковых версий берётся встроенная. Если исправных нет, тоже она: ошибка запуска скажет, чего не хватает.
    private var current: YtDlpCopy {
        let text = try? String(contentsOf: bundled.appending(path: "version.txt"), encoding: .utf8)
        let version = text.flatMap { VersionNumber($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        // Без номера встроенная версия считается самой старой.
        let bundledCopy = YtDlpCopy(folder: bundled, version: version ?? VersionNumber("0")!)
        return ([bundledCopy] + downloaded).filter(\.isIntact).max { $0.version < $1.version } ?? bundledCopy
    }

    private var downloaded: [YtDlpCopy] {
        names.compactMap { name in
            VersionNumber(name).map { YtDlpCopy(folder: updates.appending(path: name), version: $0) }
        }
    }

    private var names: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: updates.path)) ?? []
    }
}

/// Чем закончилось обновление yt-dlp.
public enum YtDlpUpdateResult: Equatable, Sendable {
    case upToDate
    case installed(version: String)
    /// Работает прежняя версия. Причина нужна разработчику, человеку о ней не сообщают.
    case failed(reason: String)

    static let cancelled = failed(reason: "cancelled")
}

/// Одна копия yt-dlp на диске.
struct YtDlpCopy {
    let folder: URL
    let version: VersionNumber

    var program: URL { folder.appending(path: "yt-dlp_macos") }

    /// Есть ли в папке программа, которую можно запустить.
    var isIntact: Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: program.path, isDirectory: &isFolder) && !isFolder.boolValue
            && FileManager.default.isExecutableFile(atPath: program.path)
    }

    /// Работает ли эта программа прямо сейчас, кем бы она ни была запущена.
    var isRunning: Bool {
        var process: pid_t = 0
        return proc_listpidspath(UInt32(PROC_ALL_PIDS), 0, program.path, 0, &process, Int32(MemoryLayout<pid_t>.size)) > 0
    }
}
