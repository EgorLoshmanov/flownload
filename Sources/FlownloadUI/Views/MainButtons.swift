import FlownloadCore
import SwiftUI

/// Кнопки под карточкой видео. Главная — справа, её нажимает и Enter.
struct MainButtons: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel

    var body: some View {
        switch model.stage {
        case .choosing:
            row {
                button(ScreenTexts.download, action: model.download)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canDownload)
            }
        case .finished:
            row {
                button(ScreenTexts.anotherQuality, action: model.chooseAgain)
                button(ScreenTexts.showInFinder, action: model.showInFinder).keyboardShortcut(.defaultAction)
            }
        case .failed(let failure) where model.video != nil:
            row {
                button(ScreenTexts.back, action: model.chooseAgain).keyboardShortcut(.cancelAction)
                if failure.canRetry {
                    button(ScreenTexts.retry, action: model.retry).keyboardShortcut(.defaultAction)
                }
            }
        case .start, .lookingUp, .downloading, .failed:
            EmptyView()
        }
    }

    private func row(@ViewBuilder _ buttons: () -> some View) -> some View {
        HStack {
            Spacer()
            buttons()
        }
        .controlSize(.large)
        .padding([.horizontal, .bottom], 20)
    }

    private func button(_ title: Phrase, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title, in: language) }
    }
}
