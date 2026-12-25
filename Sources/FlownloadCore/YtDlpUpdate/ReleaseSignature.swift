import CryptoKit
import Foundation
import Security

/// Проверяет подпись OpenPGP, которой авторы yt-dlp заверяют контрольные суммы выпуска.
///
/// Понимает только такие подписи, какие они ставят: двоичная, версии 4, RSA и SHA-512. Всё остальное, в том числе
/// испорченные данные, считается неверной подписью.
enum ReleaseSignature {
    /// - Parameter key: открытый ключ RSA, записан по правилам PKCS#1.
    static func isValid(_ signature: Data, of content: Data, key: Data) -> Bool {
        var reader = ByteReader(Array(signature))
        var isValid = false
        // Подписей в файле бывает несколько, например старым ключом и новым. Хватит одной верной, но читаться должны все.
        while !reader.isEmpty {
            // 0x89 означает подпись, за ним её длина.
            guard reader.number(1) == 0x89, let length = reader.number(2), let packet = reader.bytes(length) else { return false }
            isValid = matches(packet, content, key) || isValid
        }
        return isValid
    }

    private static func matches(_ packet: [UInt8], _ content: Data, _ key: Data) -> Bool {
        var reader = ByteReader(packet)
        guard reader.bytes(4) == [4, 0, 1, 10],  // версия 4, подписан файл, RSA, SHA-512
              // Сведения о подписи: сначала защищённые ею самой, например время, потом незащищённые.
              let detailsLength = reader.number(2), reader.bytes(detailsLength) != nil,
              let hintsLength = reader.number(2), reader.bytes(hintsLength) != nil,
              let beginning = reader.bytes(2),
              let bits = reader.number(2), let number = reader.bytes((bits + 7) / 8), reader.isEmpty
        else { return false }

        let details = packet.prefix(6 + detailsLength)
        var hash = SHA512()
        hash.update(data: content)
        hash.update(data: details)
        hash.update(data: [4, 0xFF] + withUnsafeBytes(of: UInt32(details.count).bigEndian, Array.init))
        let digest = Data(hash.finalize())

        let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary
        guard digest.starts(with: beginning), let key = SecKeyCreateWithData(key as CFData, attributes, nil),
              number.count <= SecKeyGetBlockSize(key)
        else { return false }
        // Нули в начале числа в подпись не записывают, а macOS ждёт его целиком.
        let value = Data(count: SecKeyGetBlockSize(key) - number.count) + number
        return SecKeyVerifySignature(key, .rsaSignatureDigestPKCS1v15SHA512, digest as CFData, value as CFData, nil)
    }
}

/// Читает байты по порядку. Если их не хватает, вместо ответа `nil`.
private struct ByteReader {
    private var rest: ArraySlice<UInt8>

    init(_ bytes: [UInt8]) {
        rest = bytes[...]
    }

    var isEmpty: Bool { rest.isEmpty }

    mutating func bytes(_ count: Int) -> [UInt8]? {
        guard count <= rest.count else { return nil }
        defer { rest = rest.dropFirst(count) }
        return Array(rest.prefix(count))
    }

    /// Целое число из одного или нескольких байт, старшие идут первыми.
    mutating func number(_ size: Int) -> Int? {
        bytes(size)?.reduce(0) { $0 << 8 | Int($1) }
    }
}
