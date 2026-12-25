import AppKit
import FlownloadCore
import FlownloadUI
import SwiftUI

// Инструмент разработчика: снимает все состояния окна на двух языках и в двух темах.
//
// Все снимки: scripts/snapshots.sh. Только часть: scripts/snapshots.sh card error. Они появляются в build/snapshots/.
// Окна открываются позади остальных и не мешают работать за компьютером. В само приложение инструмент не входит.

let folder = URL(filePath: CommandLine.arguments.dropFirst().first ?? "build/snapshots")
let filters = CommandLine.arguments.dropFirst(2).prefix { !$0.hasPrefix("-") }
/// Снимать окно с тенью, как его видно на экране. Нужно для картинок на странице GitHub.
let withShadow = UserDefaults.standard.bool(forKey: "Shadow")

/// Язык системных надписей выбирается при запуске, поэтому для каждого языка инструмент запускает сам себя ещё раз.
func takeSnapshotsInEveryLanguage() throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    if filters.isEmpty {
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.pathExtension == "png" {
            try FileManager.default.removeItem(at: file)
        }
    }
    let copies = try AppLanguage.allCases.map { language in
        try Process.run(
            URL(filePath: CommandLine.arguments[0]),
            arguments: [folder.path] + filters + [
                "-SnapshotLanguage", language.rawValue, "-AppleLanguages", "(\(language.rawValue))", "-Shadow", withShadow ? "YES" : "NO",
            ]
        )
    }
    copies.forEach { $0.waitUntilExit() }
    exit(copies.allSatisfy { $0.terminationStatus == 0 } ? 0 : 1)
}

func takeSnapshots(in language: AppLanguage) async throws {
    for scene in Scene.all(in: language) where filters.isEmpty || filters.contains(where: scene.name.contains) {
        for (theme, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let model = ScreenModel(services: scene.services)
            let window = ActiveWindow(contentViewController: NSHostingController(
                rootView: MainScreen(model: model).environment(\.appLanguage, language)
            ))
            window.title = "Flownload"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.appearance = NSAppearance(named: appearance)
            window.orderBack(nil)

            await scene.prepare(model)
            // Окно сжимается не сразу (см. ScreenChange), и обложка появляется чуть позже: ждём, пока всё успокоится.
            try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval + 0.4))
            let file = folder.appending(path: "\(scene.name)-\(language.rawValue)-\(theme).png")
            guard let picture = window.picture(withShadow: withShadow),
                  let data = NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])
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

guard let language = UserDefaults.standard.string(forKey: "SnapshotLanguage").flatMap(AppLanguage.init) else {
    try takeSnapshotsInEveryLanguage()
    exit(0)
}
SystemSetup.declareLanguages()
SystemSetup.useOwnPasteboard()
NSApplication.shared.setActivationPolicy(.accessory)
Task {
    do {
        try await takeSnapshots(in: language)
        exit(0)
    } catch {
        print("Ошибка: \(error)")
        exit(1)
    }
}
NSApplication.shared.run()
