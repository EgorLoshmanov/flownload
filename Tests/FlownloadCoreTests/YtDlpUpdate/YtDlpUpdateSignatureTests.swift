import CryptoKit
@testable import FlownloadCore
import Foundation
import TestSupport
import Testing

/// Признак 8.2: подпись выпуска. Настоящие файлы и подпись авторов yt-dlp лежат в samples/yt-dlp-release.
@Suite(.timeLimit(.minutes(1)))
struct YtDlpUpdateSignatureTests {
    let sums: Data
    let signature: Data
    let key = YtDlpSource().key

    init() throws {
        let sample = ProjectPaths.root.appending(path: "samples/yt-dlp-release/2026.12.12")
        sums = try Data(contentsOf: sample.appending(path: "SHA2-256SUMS"))
        signature = try Data(contentsOf: sample.appending(path: "SHA2-256SUMS.sig"))
    }

    @Test("Настоящая подпись авторов yt-dlp верна")
    func acceptsTheRealSignature() {
        #expect(ReleaseSignature.isValid(signature, of: sums, key: key))
    }

    @Test("В коде записан именно ключ авторов yt-dlp: отпечаток как в docs/youtube-formats.md")
    func keepsTheOfficialKey() throws {
        // Отпечаток считается не только по ключу, но и по времени его создания: 26 февраля 2023 года.
        let created: [UInt8] = [0x63, 0xFB, 0xF0, 0x2E]
        let modulus = key.dropFirst(9).prefix(512)
        let exponent = key.suffix(3)
        let body = [4] + created + [1, 0x10, 0x00] + modulus + [0, 17] + exponent
        let fingerprint = Insecure.SHA1.hash(data: [0x99, UInt8(body.count >> 8), UInt8(body.count & 0xFF)] + body)

        #expect(key.count == 526)
        #expect(fingerprint.map { String(format: "%02X", $0) }.joined() == "AC0CBBE6848D6A873464AF4E57CF65933B5A7581")
    }

    @Test("Если в суммах изменить хоть один байт, подпись не подходит")
    func noticesAnyChangeInTheSums() {
        let accepted = sums.indices.filter { index in
            var changed = sums
            changed[index] ^= 1
            return ReleaseSignature.isValid(signature, of: changed, key: key)
        }

        #expect(accepted == [])
        #expect(!ReleaseSignature.isValid(signature, of: Data(), key: key))
        #expect(!ReleaseSignature.isValid(signature, of: sums + [0x0A], key: key))
    }

    @Test("Если в подписи испортить хоть один бит, она не подходит")
    func noticesAnyDamageToTheSignature() {
        // Подсказку, чей это ключ, не защищает ни одна программа: на проверку она не влияет.
        let hint = 40..<50
        var accepted: [Int] = []
        for index in signature.indices where !hint.contains(index) {
            for bit in 0..<8 {
                var damaged = signature
                damaged[index] ^= 1 << bit
                if ReleaseSignature.isValid(damaged, of: sums, key: key) { accepted.append(index) }
            }
        }

        #expect(accepted == [])
    }

    @Test("Обрезанная подпись и подпись с мусором в конце не подходят")
    func refusesWrongLength() {
        #expect(signature.indices.filter { ReleaseSignature.isValid(signature.prefix($0), of: sums, key: key) } == [])
        #expect(!ReleaseSignature.isValid(signature + [0], of: sums, key: key))
        #expect(!ReleaseSignature.isValid(signature + signature.prefix(100), of: sums, key: key))
    }

    @Test("Любой мусор вместо подписи — это отказ, а не падение")
    func survivesGarbage() {
        var dice = Dice()
        for _ in 1...20_000 {
            var garbage = Data((0..<Int.random(in: 0...600, using: &dice)).map { _ in UInt8.random(in: 0...255, using: &dice) })
            // Половина похожа на подпись: начало настоящее, а длины внутри случайные.
            if Bool.random(using: &dice) { garbage = signature.prefix(Int.random(in: 1...9, using: &dice)) + garbage }
            #expect(!ReleaseSignature.isValid(garbage, of: sums, key: key))
        }
        #expect(!ReleaseSignature.isValid(signature, of: sums, key: Data()))
        #expect(!ReleaseSignature.isValid(signature, of: sums, key: Data("не ключ".utf8)))
    }

    @Test("Подпись чужим ключом не подходит, даже если сделана по всем правилам")
    func refusesAForeignKey() {
        let foreign = TestKey.foreign.sign(sums)

        #expect(ReleaseSignature.isValid(foreign, of: sums, key: TestKey.foreign.publicKey))
        #expect(!ReleaseSignature.isValid(foreign, of: sums, key: TestKey.trusted.publicKey))
        #expect(!ReleaseSignature.isValid(foreign, of: sums, key: key))
    }

    @Test("Подпись другого вида не подходит: авторы yt-dlp таких не ставят", arguments: [
        [3, 0, 1, 10], [5, 0, 1, 10],  // другая версия
        [4, 1, 1, 10], [4, 0x10, 1, 10],  // подписан не файл
        [4, 0, 3, 10], [4, 0, 22, 10],  // не тот вид ключа
        [4, 0, 1, 2], [4, 0, 1, 8],  // другой хеш, в том числе ненадёжный SHA-1
    ] as [[UInt8]])
    func refusesOtherKinds(kind: [UInt8]) {
        let key = TestKey.trusted

        #expect(!ReleaseSignature.isValid(key.sign(sums, kind: kind), of: sums, key: key.publicKey))
    }

    @Test("Подпись верна и тогда, когда её число начинается с нулей: так бывает у одного выпуска из 256")
    func acceptsShortNumbers() throws {
        let key = TestKey.trusted
        let usual = 3 + 12 + 2 + 2 + 2 + 256
        let short = try #require((0...).lazy.map { number in
            let content = Data("\(number)".utf8)
            return (content: content, signature: key.sign(content))
        }.first { $0.signature.count < usual })

        #expect(ReleaseSignature.isValid(short.signature, of: short.content, key: key.publicKey))
    }

    @Test("Если авторы, меняя ключ, подпишут выпуск и старым, и новым, хватит одной верной подписи")
    func oneValidSignatureIsEnough() {
        let trusted = TestKey.trusted.sign(sums)
        let foreign = TestKey.foreign.sign(sums)
        let key = TestKey.trusted.publicKey

        #expect(ReleaseSignature.isValid(foreign + trusted, of: sums, key: key))
        #expect(ReleaseSignature.isValid(trusted + foreign, of: sums, key: key))
        #expect(!ReleaseSignature.isValid(foreign + foreign, of: sums, key: key))
    }
}

/// Случайные числа, которые при каждом запуске одни и те же: иначе упавшую проверку не повторить.
private struct Dice: RandomNumberGenerator {
    private var state: UInt64 = 20_261_212

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var number = state
        number = (number ^ (number >> 30)) &* 0xBF58_476D_1CE4_E5B9
        number = (number ^ (number >> 27)) &* 0x94D0_49BB_1331_11EB
        return number ^ (number >> 31)
    }
}
