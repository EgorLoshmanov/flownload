import AppKit
import SwiftUI

/// Выделяет в поле неподходящую ссылку, чтобы следующая встала на её место, как в адресной строке Safari.
///
/// Пока в поле стоит курсор, оно само не показывает перемен, которые сделала модель, и новая ссылка приклеилась бы к прежней.
struct WrongLinkSelector: NSViewRepresentable {
    /// Что должно остаться в поле.
    let text: String
    /// Сколько раз приложение ответило, что ссылка не подходит.
    let answers: Int

    func makeCoordinator() -> Memory { Memory(answers: answers) }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard context.coordinator.answers != answers else { return }
        context.coordinator.answers = answers
        // Прямо во время обновления окна менять текст в поле нельзя.
        Task {
            guard let field = view.window?.firstResponder as? NSTextView, field.isFieldEditor else { return }
            if field.string != text {
                field.insertText(text, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
            }
            field.selectAll(nil)
        }
    }

    final class Memory {
        var answers: Int

        init(answers: Int) { self.answers = answers }
    }
}
