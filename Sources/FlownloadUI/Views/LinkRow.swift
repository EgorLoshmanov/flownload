import FlownloadCore
import SwiftUI

/// Поле для ссылки и кнопка вставки.
struct LinkRow: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel
    let focus: FocusState<FocusTarget?>.Binding

    var body: some View {
        HStack {
            TextField(text: Binding { model.linkText } set: { model.editLink($0) }, prompt: Text(ScreenTexts.link, in: language)) {
                Text(ScreenTexts.link, in: language)
            }
            .labelsHidden()
            .textFieldStyle(.plain)
            .focused(focus, equals: .link)
            .onSubmit(model.confirm)
            .background { WrongLinkSelector(text: model.linkText, answers: model.wrongLinks) }

            // На первом экране вставить ссылку — главное действие, дальше главной становится другая кнопка.
            if model.stage == .start {
                pasteButton.buttonStyle(.borderedProminent)
            } else {
                pasteButton
            }
        }
        .disabled(!model.acceptsLink)
    }

    /// Стандартная кнопка вставки: macOS знает, что человек нажал её сам, и не показывает предупреждение о буфере обмена.
    private var pasteButton: some View {
        PasteButton(payloadType: String.self) { texts in
            if let text = texts.first { model.paste(text) }
        }
    }
}
