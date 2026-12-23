import FlownloadCore
import SwiftUI

/// Файл готов.
struct FinishedRow: View {
    @Environment(\.appLanguage) private var language
    let file: URL

    var body: some View {
        ResultRow(title: ScreenTexts.finished.text(in: language), details: file.lastPathComponent) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .green)
        }
        .help(file.lastPathComponent)
    }
}

/// Загрузка не удалась.
struct FailureRow: View {
    @Environment(\.appLanguage) private var language
    let failure: ScreenModel.Failure

    var body: some View {
        ResultRow(title: failure.message.title.text(in: language), details: failure.message.advice.text(in: language)) {
            WarningIcon()
        }
    }
}

/// Жёлтый треугольник, как в системных предупреждениях.
struct WarningIcon: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
    }
}

private struct ResultRow<Icon: View>: View {
    let title: String
    let details: String
    @ViewBuilder let icon: Icon

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(details)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .truncationMode(.middle)
                    .lineLimit(4)
            }
        } icon: {
            icon
        }
    }
}
