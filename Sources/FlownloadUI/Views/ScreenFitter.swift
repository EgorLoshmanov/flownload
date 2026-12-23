import AppKit
import SwiftUI

/// Следит, чтобы окно помещалось на экране целиком. Растёт оно вниз, поэтому у нижнего края его нужно сдвигать вверх.
struct ScreenFitter: NSViewRepresentable {
    /// Сколько места по высоте есть у содержимого окна.
    @Binding var maxHeight: CGFloat?

    func makeNSView(context: Context) -> FittingView {
        let view = FittingView()
        view.onScreenChange = { maxHeight = $0 }
        return view
    }

    func updateNSView(_ view: FittingView, context: Context) {}

    final class FittingView: NSView {
        var onScreenChange: (CGFloat) -> Void = { _ in }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            for (name, action) in [
                (NSWindow.didResizeNotification, #selector(stayOnScreen)),
                (NSWindow.didChangeScreenNotification, #selector(measure)),
            ] {
                NotificationCenter.default.addObserver(self, selector: action, name: name, object: window)
            }
            NotificationCenter.default.addObserver(
                self, selector: #selector(measure), name: NSApplication.didChangeScreenParametersNotification, object: nil
            )
            measure()
        }

        @objc private func measure() {
            guard let window, let screen = window.screen ?? NSScreen.main else { return }
            onScreenChange(screen.visibleFrame.height - (window.frame.height - window.contentLayoutRect.height))
        }

        @objc private func stayOnScreen() {
            guard let window, let visible = window.screen?.visibleFrame, window.frame.minY < visible.minY else { return }
            window.setFrameOrigin(NSPoint(x: window.frame.minX, y: min(visible.minY, visible.maxY - window.frame.height)))
        }
    }
}
