import AppKit
import FlownloadCore
import FlownloadUI
import SwiftUI

// Инструмент разработчика: снимает окно приложения на двух языках и в двух темах.
// Запуск: scripts/snapshots.sh, снимки появляются в build/snapshots/. В само приложение он не входит.
//
// Окна открываются позади остальных и не мешают работать за компьютером.

let folder = URL(filePath: CommandLine.arguments.dropFirst().first ?? "build/snapshots")
let screens: [(name: String, view: AnyView)] = [
    ("start", AnyView(MainScreen())),
]

/// Снимает собственное окно вместе с заголовком и системными эффектами. Разрешение на запись экрана для этого не нужно.
/// Функция убрана из набора SDK, но в системе осталась, поэтому ищем её по имени.
func picture(of window: NSWindow) -> CGImage? {
    typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
    let onlyThisWindow: UInt32 = 8
    let withoutShadow: UInt32 = 1
    return unsafeBitCast(address, to: Capture.self)(.null, onlyThisWindow, UInt32(window.windowNumber), withoutShadow)?
        .takeRetainedValue()
}

func takeSnapshots() async throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let themes: [(name: String, appearance: NSAppearance.Name)] = [("light", .aqua), ("dark", .darkAqua)]
    for screen in screens {
        for language in AppLanguage.allCases {
            for theme in themes {
                let window = NSWindow(contentViewController: NSHostingController(
                    rootView: screen.view.environment(\.appLanguage, language)
                ))
                window.title = "Flownload"
                window.styleMask = [.titled, .closable, .miniaturizable]
                window.appearance = NSAppearance(named: theme.appearance)
                window.orderBack(nil)
                try await Task.sleep(for: .milliseconds(400))
                let file = folder.appending(path: "\(screen.name)-\(language.rawValue)-\(theme.name).png")
                guard let image = picture(of: window),
                      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else {
                    print("Не удалось снять \(file.lastPathComponent)")
                    exit(1)
                }
                try data.write(to: file)
                print(file.path)
                window.orderOut(nil)
            }
        }
    }
}

NSApplication.shared.setActivationPolicy(.accessory)
Task {
    do {
        try await takeSnapshots()
        exit(0)
    } catch {
        print("Ошибка: \(error)")
        exit(1)
    }
}
NSApplication.shared.run()
