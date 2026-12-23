import AppKit
import SwiftUI

/// Обложки выдуманных видео. Нарисованы кодом и лежат во временной папке, как скачанные картинки.
enum DemoCover: String {
    case aurora
    case mountains
    case sunset

    /// Файл с обложкой. Рисуется один раз.
    var file: URL? {
        let file = URL.temporaryDirectory.appending(path: "Flownload-demo/\(rawValue).png")
        if FileManager.default.fileExists(atPath: file.path) { return file }
        guard let image = ImageRenderer(content: drawing).cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              (try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)) != nil,
              (try? data.write(to: file, options: .atomic)) != nil
        else { return nil }
        return file
    }

    @ViewBuilder private var drawing: some View {
        switch self {
        case .aurora: Aurora().frame(width: 640, height: 360)
        case .mountains: Mountains().frame(width: 640, height: 360)
        case .sunset: Sunset().frame(width: 360, height: 640)
        }
    }
}

/// Холм или гора: плавная линия, ниже которой всё закрашено.
private struct Ridge: Shape {
    var base: Double
    var height: Double
    var waves: Double
    var shift: Double

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            for step in 0...120 {
                let x = Double(step) / 120
                let line = sin(x * waves + shift) * 0.6 + sin(x * waves * 2.3 + shift * 1.7) * 0.3 + sin(x * waves * 5.1 + shift) * 0.1
                path.addLine(to: CGPoint(x: rect.width * x, y: rect.height * (base - height * line)))
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
    }
}

private struct Aurora: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.05, blue: 0.16), Color(red: 0.05, green: 0.2, blue: 0.3)], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                for star in 0..<90 {
                    let x = abs(sin(Double(star) * 12.9898)) * size.width, y = abs(sin(Double(star) * 78.233)) * size.height * 0.7
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(.white.opacity(0.3 + abs(sin(Double(star))) * 0.6)))
                }
            }
            ForEach(0..<3, id: \.self) { band in
                Ridge(base: 0.38 + Double(band) * 0.09, height: 0.12, waves: 5, shift: Double(band) * 1.3)
                    .fill(LinearGradient(
                        colors: [[Color.mint, .green, .teal][band].opacity(0.85), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.62)
                    ))
                    .blur(radius: 14)
            }
            Ridge(base: 0.8, height: 0.09, waves: 6, shift: 0.4).fill(Color(red: 0.03, green: 0.09, blue: 0.14))
            Ridge(base: 0.92, height: 0.05, waves: 9, shift: 2).fill(Color(red: 0.01, green: 0.03, blue: 0.06))
            Circle().fill(.orange).frame(width: 16).blur(radius: 3).offset(x: 110, y: 138)
            Circle().fill(.orange.opacity(0.5)).frame(width: 70).blur(radius: 22).offset(x: 110, y: 138)
        }
        .clipped()
    }
}

private struct Mountains: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.36, green: 0.5, blue: 0.78), Color(red: 0.98, green: 0.74, blue: 0.62), Color(red: 1, green: 0.88, blue: 0.7)],
                startPoint: .top, endPoint: .bottom
            )
            Circle().fill(.white.opacity(0.9)).frame(width: 46).blur(radius: 2).offset(x: 120, y: -40)
            ForEach(0..<5, id: \.self) { layer in
                let depth = Double(layer) / 4
                Ridge(base: 0.5 + depth * 0.4, height: 0.2 - depth * 0.08, waves: 5 + depth * 5, shift: 1.1 + depth * 7)
                    .fill(Color(red: 0.62 - depth * 0.5, green: 0.52 - depth * 0.36, blue: 0.68 - depth * 0.36))
            }
        }
        .clipped()
    }
}

private struct Sunset: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.24, green: 0.16, blue: 0.42), Color(red: 0.9, green: 0.38, blue: 0.4), Color(red: 1, green: 0.72, blue: 0.36)],
                startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.62)
            )
            Circle().fill(Color(red: 1, green: 0.93, blue: 0.7)).frame(width: 130).offset(y: 40)
            Rectangle()
                .fill(LinearGradient(colors: [Color(red: 0.75, green: 0.34, blue: 0.38), Color(red: 0.13, green: 0.1, blue: 0.26)], startPoint: .top, endPoint: .bottom))
                .frame(height: 256)
                .frame(maxHeight: .infinity, alignment: .bottom)
            VStack(spacing: 12) {
                ForEach(0..<7, id: \.self) { ripple in
                    Capsule().fill(Color(red: 1, green: 0.86, blue: 0.6).opacity(0.75 - Double(ripple) * 0.09))
                        .frame(width: 130 - CGFloat(ripple) * 13, height: 5)
                }
            }
            .offset(y: 135)
        }
        .clipped()
    }
}
