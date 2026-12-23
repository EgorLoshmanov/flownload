import AppKit
import SwiftUI

/// Делает смену экранов спокойной. Новый экран виден сразу, но щелчки начинают действовать чуть позже, и тогда же сжимается окно.
///
/// Иначе второе нажатие двойного щелчка попало бы в то, что появилось под курсором, а у «Скачать» — мимо окна, в чужую программу.
struct ScreenChange<Screen: Equatable>: ViewModifier {
    let screen: Screen
    /// Экран, который виден уже достаточно долго.
    @State private var settledScreen: Screen?
    /// Высота содержимого сейчас и до смены экрана.
    @State private var height: CGFloat?
    @State private var previousHeight: CGFloat?

    private var isSettled: Bool { screen == settledScreen }

    private var windowHeight: CGFloat? {
        guard let height, let previousHeight, !isSettled else { return height }
        return max(height, previousHeight)
    }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                height = $0
                if isSettled { previousHeight = $0 }
            }
            .allowsHitTesting(isSettled)
            .frame(height: windowHeight, alignment: .top)
            .task(id: screen) {
                guard (try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))) != nil else { return }
                settledScreen = screen
                previousHeight = height
            }
    }
}
