import AppKit
import FlownloadCore

/// То, что окно просит сделать у macOS.
enum SystemActions {
    /// Системное окно выбора папки. Если человек передумал, возвращает `nil`.
    static func askForFolder(insteadOf folder: URL) async -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = folder
        panel.prompt = ScreenTexts.useFolder.text(in: .preferred())
        let answer = if let window = NSApp.keyWindow { await panel.beginSheetModal(for: window) } else { await panel.begin() }
        return answer == .OK ? panel.url : nil
    }

    /// Открывает папку с файлом и выделяет его.
    static func showInFinder(_ file: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }

    /// Открывает страницу в браузере.
    static func openPage(_ page: URL) {
        NSWorkspace.shared.open(page)
    }
}
