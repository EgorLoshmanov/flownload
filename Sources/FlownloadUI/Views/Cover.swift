import SwiftUI

/// Обложка видео. Пока она загружается или если её нет, на её месте серый прямоугольник.
struct Cover: View {
    let url: URL?
    @State private var image: NSImage?

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                if let image {
                    // Вертикальную обложку показываем целиком, а у остальных обрезаем чёрные полосы.
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: image.size.width < image.size.height ? .fit : .fill)
                } else {
                    Image(systemName: "film")
                        .font(.title)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(width: 144, height: 81)
            .clipShape(.rect(cornerRadius: 8))
            .accessibilityHidden(true)
            .task(id: url) { image = await Self.load(url) }
    }

    private static func load(_ url: URL?) async -> NSImage? {
        guard let url, let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return NSImage(data: data)
    }
}
