import Foundation

/// Помнит папку, которую выбрал человек. Пока он ничего не выбрал, это «Загрузки».
public struct FolderMemory {
    private static let key = "saveFolder"
    private let defaults: UserDefaults
    private let downloads: URL

    public init(defaults: UserDefaults = .standard, downloads: URL = .downloadsDirectory) {
        self.defaults = defaults
        self.downloads = downloads
    }

    /// Выбранная папка, даже если её уже нет. О пропаже сообщает `SaveFolder`, а молча менять её на «Загрузки» нельзя.
    public var folder: URL {
        defaults.string(forKey: Self.key).flatMap { URL(string: $0) } ?? downloads
    }

    public func remember(_ folder: URL) {
        defaults.set(folder.absoluteString, forKey: Self.key)
    }
}
