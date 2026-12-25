import FlownloadCore
import SwiftUI

/// Что и в каком качестве скачать.
struct ChoiceRows: View {
    @Environment(\.appLanguage) private var language
    @Bindable var model: ScreenModel
    let video: VideoDetails
    let focus: FocusState<FocusTarget?>.Binding

    var body: some View {
        Picker(selection: $model.sound) {
            ForEach(SoundChoice.allCases, id: \.self) { Text(ScreenTexts.choice($0), in: language) }
        } label: {
            Text(ScreenTexts.sound, in: language)
            if video.audioFormatID == nil { Text(ScreenTexts.noSoundInVideo, in: language) }
        }
        .pickerStyle(.segmented)
        .disabled(model.availableSounds.count < 2)
        .accessibilityLabel(ScreenTexts.sound.text(in: language))

        if model.sound == .soundOnly {
            LabeledContent {
                SizeText(bytes: model.bytes(for: nil))
            } label: {
                Text(ScreenTexts.approximateSize, in: language)
            }
        } else {
            QualityTable(model: model, qualities: video.qualities)
                .focused(focus, equals: .qualities)
        }

        if model.needsVLC {
            ConversionRow(converts: $model.convertsForQuickTime)
        }
    }
}

/// Все качества от худшего к лучшему. Таблица видна целиком, прокручивать её не нужно.
private struct QualityTable: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel
    let qualities: [QualityOption]
    /// Меняется, когда человек щёлкнул мимо строк. Модель выбор не снимает, и таблица должна показать его снова.
    @State private var emptyClicks = 0

    var body: some View {
        let _ = emptyClicks
        Table(qualities, selection: Binding { model.quality } set: { quality in
            if let quality { model.quality = quality } else { emptyClicks += 1 }
        }) {
            TableColumn(ScreenTexts.quality.text(in: language)) { Text($0.label) }
            TableColumn(ScreenTexts.approximateSize.text(in: language)) { SizeText(bytes: model.bytes(for: $0)) }
                .alignment(.trailing)
        }
        .frame(height: 28 + 24 * CGFloat(qualities.count))
        .scrollBounceBehavior(.basedOnSize)
        // Если на другой версии macOS строки окажутся выше, полоса подскажет, что список можно прокрутить.
        .scrollIndicators(.automatic)
        .accessibilityLabel(ScreenTexts.quality.text(in: language))
    }
}

/// Предупреждение о VLC и галочка «Преобразовать для QuickTime».
private struct ConversionRow: View {
    @Environment(\.appLanguage) private var language
    @Binding var converts: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Значок занимает столько же места, сколько сама галочка: тексты начинаются на одной линии.
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                WarningIcon().frame(width: 16)
                Text(ScreenTexts.needsVLC, in: language)
            }
            Toggle(isOn: $converts) {
                Text(ScreenTexts.convert, in: language)
                Text(ScreenTexts.convertTakesLonger, in: language)
            }
            .toggleStyle(.checkbox)
        }
    }
}

/// Примерный размер файла. Если YouTube его не сообщил, вместо числа стоит прочерк.
private struct SizeText: View {
    @Environment(\.appLanguage) private var language
    let bytes: Int64?

    var body: some View {
        Group {
            if let bytes {
                Text(Formats.size(bytes, in: language)).monospacedDigit()
            } else {
                Text(verbatim: "—")
                    .accessibilityElement()
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityLabel(ScreenTexts.unknownSize.text(in: language))
            }
        }
        .foregroundStyle(.secondary)
    }
}

/// Папка, в которую попадёт файл.
struct FolderRow: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel

    var body: some View {
        LabeledContent {
            HStack {
                Image(nsImage: NSWorkspace.shared.icon(forFile: model.folder.path))
                    .resizable()
                    .frame(width: 18, height: 18)
                    .accessibilityHidden(true)
                Text(FileManager.default.displayName(atPath: model.folder.path))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(model.folder.path)
                Button { Task { await model.changeFolder() } } label: { Text(ScreenTexts.changeFolder, in: language) }
                    .accessibilityLabel(ScreenTexts.changeFolderSpoken.text(in: language))
            }
        } label: {
            Text(ScreenTexts.folder, in: language)
        }
    }
}
