import AppKit

/// Окно, которое выглядит активным, хотя остаётся позади остальных и не забирает клавиатуру у человека за компьютером.
final class ActiveWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    // По этим внутренним вопросам macOS решает, рисовать ли окно и его элементы яркими.
    @objc func hasKeyAppearance() -> Bool { true }
    @objc func hasMainAppearance() -> Bool { true }
    @objc func _hasActiveAppearance() -> Bool { true }
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    @objc func _hasActiveControls() -> Bool { true }
    @objc func _hasKeyAppearance() -> Bool { true }
    @objc func _hasMainAppearance() -> Bool { true }
    @objc func _forceMainAppearance() -> Bool { true }
    @objc func _isKeyWindow() -> Bool { true }

    /// Снимает окно вместе с заголовком и системными эффектами. Разрешение на запись экрана для этого не нужно.
    /// Функция убрана из набора SDK, но в системе осталась, поэтому ищем её по имени.
    func picture(withShadow: Bool) -> CGImage? {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let onlyThisWindow: UInt32 = 8
        let withoutShadow: UInt32 = 1, usual: UInt32 = 0
        return unsafeBitCast(address, to: Capture.self)(.null, onlyThisWindow, UInt32(windowNumber), withShadow ? usual : withoutShadow)?.takeRetainedValue()
    }
}
