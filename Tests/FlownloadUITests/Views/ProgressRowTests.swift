import AppKit
import FlownloadCore
@testable import FlownloadUI
import SwiftUI
import Testing

/// Строка хода, собранная так же, как в окне. Само окно на экране не появляется.
@MainActor
struct ProgressRowTests {
    let screen = TestScreen()

    @Test("6.5. Второй шаг начинается с пустой полосы, а не с конца первой")
    func everyStepHasItsOwnBar() async throws {
        try await screen.show(.test())
        screen.model.quality = "2160p"
        screen.model.convertsForQuickTime = true
        try await screen.startDownload()
        let request = screen.service.downloads[0].question
        #expect(request.convertForQuickTime)

        let row = NSHostingView(rootView: AnyView(EmptyView()))
        /// Показывает ход и возвращает полосу, которая для него нарисована.
        func bar(_ stage: DownloadProgress.Stage, _ fraction: Double) throws -> NSProgressIndicator {
            let progress = DownloadProgress(stage: stage, fraction: fraction, secondsLeft: nil)
            row.rootView = AnyView(ProgressRow(model: screen.model, request: request, progress: progress).frame(width: 500))
            row.frame.size = row.fittingSize
            row.layoutSubtreeIfNeeded()
            return try #require(Self.bars(in: row).first)
        }

        let first = try bar(.downloading, 0.5)
        #expect(try bar(.downloading, 0.99) === first)
        // Одна и та же полоса поехала бы от конца к началу у всех на глазах, хотя рядом уже написано «0 %».
        let second = try bar(.converting, 0)
        #expect(second !== first)
        #expect(second.doubleValue == 0)
    }

    private static func bars(in view: NSView) -> [NSProgressIndicator] {
        view.subviews.flatMap { ($0 as? NSProgressIndicator).map { [$0] } ?? bars(in: $0) }
    }
}
