import FlownloadCore
import SwiftUI

/// Ход загрузки или преобразования.
struct ProgressRow: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel
    let request: DownloadRequest
    let progress: DownloadProgress?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(ScreenTexts.step(progress?.stage ?? .downloading, of: request), in: language)
                Spacer()
                if let progress { Text(Formats.percent(progress.fraction, in: language)).monospacedDigit() }
            }
            .accessibilityHidden(true)
            bar.accessibilityLabel(ScreenTexts.step(progress?.stage ?? .downloading, of: request).text(in: language))
            HStack {
                if let seconds = progress?.secondsLeft {
                    Text(Formats.timeLeft(seconds, in: language))
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Spacer()
                // Кнопка стоит не там, где была «Скачать», чтобы двойное нажатие не отменило загрузку сразу.
                Button { model.cancel() } label: { Text(ScreenTexts.cancel, in: language) }
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    /// Это разные полосы. Если менять долю у одной и той же, бегущая так и останется бегущей,
    /// а при переходе ко второму шагу полная полоса ещё секунду ехала бы назад.
    @ViewBuilder private var bar: some View {
        if let progress {
            ProgressView(value: progress.fraction).id(progress.stage)
        } else {
            ProgressView().progressViewStyle(.linear)
        }
    }
}
