import AppKit
import FlownloadUI
import SwiftUI

@main
struct FlownloadApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Flownload", id: "main") {
            MainScreen(model: delegate.model)
        }
        .windowResizability(.contentSize)
        // Ниже остаётся место: с карточкой видео окно станет выше.
        .defaultPosition(UnitPoint(x: 0.5, y: 0.2))
        .commands { MainMenuCommands() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    // Пока настоящие части не готовы, окно работает на учебных данных. Заменить в задаче 15.
    let model = ScreenModel(services: .demo())
    private let menu = MenuKeeper()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        menu.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Окно исчезает сразу, а приложение закрывается, когда загрузка остановлена и временные файлы убраны (признак 4.3).
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        sender.windows.forEach { $0.orderOut(nil) }
        Task {
            await model.shutDown()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Cmd+V в любом месте окна. Поле для ссылки вставляет текст само, и сюда нажатие не доходит.
    @objc func paste(_ sender: Any?) {
        if let text = NSPasteboard.general.string(forType: .string) { model.paste(text) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(paste) || model.acceptsLink
    }
}
