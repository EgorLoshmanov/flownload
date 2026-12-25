import AppKit
import FlownloadCore
import FlownloadUI
import SwiftUI
import Testing

/// Окно целиком. На экране оно не появляется.
@MainActor
struct MainScreenTests {
    let screen = TestScreen()

    @Test("11.2. Полоса прокрутки есть, только когда карточка не помещается на экране")
    func scrollBar() async throws {
        let window = NSWindow(contentViewController: NSHostingController(rootView: MainScreen(model: screen.model)))
        /// Полоса прокрутки всей карточки, а не списка качеств внутри неё.
        func hasScrollBar() async throws -> Bool {
            try await screen.settle()
            window.layoutIfNeeded()
            let content = try #require(window.contentView)
            return try #require(Self.firstScrollView(in: content)).hasVerticalScroller
        }

        try await screen.show(.test())
        #expect(try await !hasScrollBar())
        // Под списком появилось предупреждение о VLC, и окно стало выше.
        screen.model.quality = "2160p"
        #expect(screen.model.needsVLC)
        #expect(try await !hasScrollBar())

        try await screen.show(.test("long", qualities: (1...100).map { .test("\($0)p", lines: $0) }, preselected: "1p"))
        #expect(try await hasScrollBar())
    }

    private static func firstScrollView(in view: NSView) -> NSScrollView? {
        if let found = view as? NSScrollView { return found }
        return view.subviews.lazy.compactMap { firstScrollView(in: $0) }.first
    }
}
