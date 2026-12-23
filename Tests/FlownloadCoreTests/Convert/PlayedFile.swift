import AVFoundation
import Testing

/// Файл, прочитанный от начала до конца через AVFoundation. На ней работает QuickTime,
/// поэтому то, что прочиталось здесь, откроется и там.
struct PlayedFile {
    struct Frame {
        /// Номер, нарисованный на кадре белыми квадратами.
        let number: Int
        let time: Double
        /// Горит ли большой квадрат, под который звучит сигнал.
        let isFlash: Bool
    }

    let isPlayable: Bool
    /// Чем сжата картинка, например «hvc1».
    let videoCodec: String
    let width: Int
    let height: Int
    /// 10 бит, кривая PQ, широкие цвета и сведения о яркости экрана, на котором ролик готовили.
    let isHDR: Bool
    let frames: [Frame]

    /// Пусто, если звука нет.
    let audioCodec: String?
    /// Когда начинается каждый сигнал.
    let beeps: [Double]
    let soundSeconds: Double

    /// Когда загорается большой квадрат.
    var flashes: [Double] {
        zip([false] + frames.map(\.isFlash), frames).filter { !$0 && $1.isFlash }.map(\.1.time)
    }

    init(_ url: URL) async throws {
        let asset = AVURLAsset(url: url)
        isPlayable = try await asset.load(.isPlayable)

        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let picture = try #require(try await video.load(.formatDescriptions).first)
        let size = CMVideoFormatDescriptionGetDimensions(picture)
        let details = CMFormatDescriptionGetExtensions(picture) as? [String: Any] ?? [:]
        videoCodec = Self.name(of: picture)
        width = Int(size.width)
        height = Int(size.height)
        isHDR = details["BitsPerComponent"] as? Int == 10
            && details["CVImageBufferTransferFunction"] as? String == "SMPTE_ST_2084_PQ"
            && details["CVImageBufferColorPrimaries"] as? String == "ITU_R_2020"
            && details["MasteringDisplayColorVolume"] != nil && details["ContentLightLevelInfo"] != nil
        frames = try Self.frames(of: video, in: asset)

        if let audio = try await asset.loadTracks(withMediaType: .audio).first {
            audioCodec = Self.name(of: try #require(try await audio.load(.formatDescriptions).first))
            (beeps, soundSeconds) = try Self.beeps(of: audio, in: asset)
        } else {
            (audioCodec, beeps, soundSeconds) = (nil, [], 0)
        }
    }

    /// Сжатый звук, как он лежит в файле. Если звук скопирован, а не перекодирован, он совпадает с исходным.
    static func compressedSound(of url: URL) async throws -> Data {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        var sound = Data()
        try read(track, in: asset, settings: nil) { sound += try $0.dataBuffer?.dataBytes() ?? Data() }
        return sound
    }

    private static func frames(of track: AVAssetTrack, in asset: AVAsset) throws -> [Frame] {
        let settings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange]
        var frames: [Frame] = []
        try read(track, in: asset, settings: settings) { sample in
            guard let image = sample.imageBuffer else { return }
            CVPixelBufferLockBaseAddress(image, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
            let brightness = try #require(CVPixelBufferGetBaseAddressOfPlane(image, 0))
            let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
            func isWhite(x: Int, y: Int) -> Bool {
                brightness.load(fromByteOffset: y * rowBytes + x * 2, as: UInt16.self) > .max / 2
            }
            let bottom = CVPixelBufferGetHeight(image) - 180
            let number = (0..<7).filter { isWhite(x: 180 + 180 * $0, y: bottom) }.reduce(0) { $0 + (1 << $1) }
            frames.append(
                Frame(number: number, time: sample.presentationTimeStamp.seconds, isFlash: isWhite(x: 360, y: 360)))
        }
        return frames
    }

    private static func beeps(of track: AVAssetTrack, in asset: AVAsset) throws -> ([Double], seconds: Double) {
        let rate = 48_000.0
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
        ]
        var beeps: [Double] = []
        var lastLoud = -Double.infinity
        var end = 0.0
        try read(track, in: asset, settings: settings) { sample in
            let start = sample.presentationTimeStamp.seconds
            let sound = try sample.dataBuffer?.dataBytes() ?? Data()
            sound.withUnsafeBytes { bytes in
                for (index, value) in bytes.bindMemory(to: Float.self).enumerated() where abs(value) > 0.05 {
                    let time = start + Double(index) / rate
                    if time - lastLoud > 0.05 { beeps.append(time) }
                    lastLoud = time
                }
            }
            end = start + Double(sample.numSamples) / rate
        }
        return (beeps, end)
    }

    private static func read(
        _ track: AVAssetTrack, in asset: AVAsset, settings: [String: Any]?, _ body: (CMSampleBuffer) throws -> Void
    ) throws {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        reader.add(output)
        reader.startReading()
        while let sample = output.copyNextSampleBuffer() { try body(sample) }
        // Если файл не дочитан до конца, здесь будет ошибка.
        if let error = reader.error { throw error }
        #expect(reader.status == .completed)
    }

    private static func name(of format: CMFormatDescription) -> String {
        let code = CMFormatDescriptionGetMediaSubType(format).bigEndian
        return withUnsafeBytes(of: code) { String(decoding: $0, as: UTF8.self) }.trimmingCharacters(in: .whitespaces)
    }
}
