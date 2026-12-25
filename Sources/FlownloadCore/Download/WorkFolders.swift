import Foundation
import System

/// Временные папки, в которых идут загрузки.
///
/// Обычно папку убирает сама загрузка. Но если приложение упало или пропало питание, папка остаётся,
/// а в ней могут быть гигабайты. Поэтому начатые папки записаны в настройках, и следующий запуск их удалит.
public struct WorkFolders: Sendable {
    private static let key = "unfinishedDownloads"
    /// Уборка при запуске идёт в фоне, и человек может начать загрузку раньше, чем она закончится. Список они меняют по очереди.
    private static let listLock = NSLock()
    /// Обращаться к настройкам можно из любого потока, но в SDK это не отмечено.
    nonisolated(unsafe) private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Убирает папки, оставшиеся от прошлых запусков. Вызывается при запуске приложения.
    public func removeAbandoned() {
        for path in unfinished {
            // Не получится, если папкой пользуется вторая открытая копия приложения или диск с папкой не подключён.
            // Тогда её уберёт один из следующих запусков.
            guard let lock = try? Self.lock(path) else { continue }
            remove(path)
            try? lock.close()
        }
    }

    /// Папки, работа в которых не закончена.
    var unfinished: [String] {
        defaults.stringArray(forKey: Self.key) ?? []
    }

    private func changeList(_ change: (inout [String]) -> Void) {
        Self.listLock.withLock {
            var list = unfinished
            change(&list)
            defaults.set(list, forKey: Self.key)
        }
    }

    /// Выполняет работу во временной папке на том же диске, что и `folder`. Потом убирает её, чем бы работа ни закончилась.
    func use<Value>(near folder: URL, work: (URL) async throws -> Value) async throws -> Value {
        var lock: FileDescriptor?
        // Без замка уборка приняла бы папку за брошенную, поэтому он нужен раньше, чем папка появится в списке.
        let place = try create(near: folder) { lock = try? Self.lock($0.path) }
        defer {
            remove(place.path)
            try? lock?.close()
        }
        return try await work(place)
    }

    /// Создаёт папку и записывает её в настройки. Место выбирает macOS: человек и другие программы его не видят.
    /// - Parameter prepare: что сделать с папкой, пока её ещё нет в списке.
    func create(near folder: URL, prepare: (URL) -> Void = { _ in }) throws(Problem) -> URL {
        do {
            let place = try FileManager.default.url(
                for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true
            )
            prepare(place)
            changeList { $0.append(place.path) }
            return place
        } catch {
            throw (error as? CocoaError)?.code == .fileWriteOutOfSpace ? .diskFull : .folderUnavailable
        }
    }

    private func remove(_ path: String) {
        do {
            try FileManager.default.removeItem(atPath: path)
            changeList { $0.removeAll { $0 == path } }
        } catch {}  // Диск отключили. Папка останется в настройках.
    }

    /// Занимает папку, пока замок не закроют. Если приложение упадёт, система закроет его сама.
    private static func lock(_ path: String) throws -> FileDescriptor {
        try .open(path, .readOnly, options: [.exclusiveLock, .nonBlocking, .closeOnExec])
    }
}
