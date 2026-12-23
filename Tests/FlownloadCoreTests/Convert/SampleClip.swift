import Foundation
import TestSupport
import Testing

/// Пробный ролик. Что в них нарисовано и как они сделаны, написано в samples/convert/README.md.
struct SampleClip: CustomTestStringConvertible, Sendable {
    let name: String
    var width = 3840
    var height = 2160
    /// Кадров в секунду. У ролика с переменной частотой — если бы ни один кадр не был пропущен.
    var rate = 30.0
    var frames = Array(0..<60)
    var hasSound = true
    var isHDR = false

    var testDescription: String { name }
    var url: URL { ProjectPaths.root.appending(path: "samples/convert/\(name).mp4") }

    static let vp9 = SampleClip(name: "vp9-aac")
    static let av1 = SampleClip(name: "av1-60fps-opus", rate: 60, frames: Array(0..<120))
    static let vertical = SampleClip(name: "vp9-vertical-aac", width: 2160, height: 3840, rate: 30_000.0 / 1001)
    static let hdr = SampleClip(name: "av1-hdr-aac", rate: 25, frames: Array(0..<50), isHDR: true)
    static let silent = SampleClip(
        name: "vp9-vfr-silent", rate: 63, frames: (0..<126).filter { $0 % 7 < 4 }, hasSound: false)

    static let all = [vp9, av1, vertical, hdr, silent]
}
