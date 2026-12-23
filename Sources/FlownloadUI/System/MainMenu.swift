import AppKit
import FlownloadCore
import SwiftUI

/// Меню приложения. Справки у него нет.
public struct MainMenuCommands: Commands {
    public init() {}

    public var body: some Commands {
        CommandGroup(replacing: .help) {}
    }
}

/// Наводит порядок в меню, которое собирает SwiftUI: прячет пустые «Вид» и «Справку» и лишние разделители, добавляет «Закрыть».
/// Меню время от времени собирается заново, поэтому порядок наводится после каждого нового пункта.
public final class MenuKeeper: NSObject {
    public func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(menuChanged), name: NSMenu.didAddItemNotification, object: nil)
        menuChanged()
    }

    @objc private func menuChanged() {
        hideExtraItems()
        // SwiftUI может ещё собирать меню, поэтому пункт добавляется, когда она закончит.
        DispatchQueue.main.async { self.addClose() }
    }

    private func hideExtraItems() {
        for top in NSApp.mainMenu?.items ?? [] {
            guard let items = top.submenu?.items else { continue }
            for (item, next) in zip(items, items.dropFirst()) where item.isSeparatorItem {
                item.isHidden = next.isSeparatorItem
            }
            top.isHidden = items.allSatisfy { $0.isSeparatorItem || $0.isHidden }
        }
    }

    /// Новые версии macOS добавляют «Закрыть» сами, если не находят в меню пункта с таким же действием.
    private func addClose() {
        let close = #selector(NSWindow.performClose)
        guard let menu = NSApp.windowsMenu, !menu.items.contains(where: { $0.action == close }) else { return }
        menu.insertItem(withTitle: ScreenTexts.close.text(in: .preferred()), action: close, keyEquivalent: "w", at: 0)
    }
}
