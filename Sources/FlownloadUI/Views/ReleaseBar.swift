import FlownloadCore
import SwiftUI

/// Сообщение о новой версии внизу окна. Работать не мешает, его можно закрыть.
struct ReleaseBar: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel
    let release: AppRelease

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                Text(ScreenTexts.newRelease(release.version), in: language)
                Spacer()
                Button { model.openReleasePage() } label: { Text(ScreenTexts.openReleasePage, in: language) }
                    .buttonStyle(.link)
                Button { model.hideRelease() } label: {
                    Label { Text(ScreenTexts.close, in: language) } icon: { Image(systemName: "xmark") }
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help(ScreenTexts.close.text(in: language))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .background(.bar)
    }
}
