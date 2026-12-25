import AppKit
import FlownloadCore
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
    let model: ScreenModel
    private let parts = AppParts()
    private let menu = MenuKeeper()
    /// Уборка остатков и обновление yt-dlp. Идут в фоне, пока приложение открыто.
    private var upkeep: Task<Void, Never>?

    override init() {
        model = ScreenModel(services: .real(video: parts.video))
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        menu.start()
        upkeep = Task { await parts.keepInOrder() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Окно исчезает сразу, а приложение закрывается, когда загрузка остановлена и временные файлы убраны (признак 4.3).
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        sender.windows.forEach { $0.orderOut(nil) }
        upkeep?.cancel()
        Task {
            await model.shutDown()
            await upkeep?.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        // Обычно хватает долей секунды. Но если зависло что-то снаружи, например сетевой диск, приложение всё равно закроется,
        // а остатки уберёт следующий запуск.
        Task {
            try? await Task.sleep(for: .seconds(10))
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
