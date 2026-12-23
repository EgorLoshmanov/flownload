/// Номер версии: «1.10.0» новее, чем «1.9». Понимает «v» в начале и версии из даты, например «2026.12.12».
public struct VersionNumber: Comparable, Sendable {
    /// Нули в конце отброшены, поэтому «1.2» и «1.2.0» равны.
    private let parts: [Int]

    /// Пусто, если это не номер версии. Тестовые выпуски вроде «1.2.0-beta» номером версии тоже не считаются.
    public init?(_ text: String) {
        guard let number = text.wholeMatch(of: /v?([0-9]+(?:\.[0-9]+)*)/)?.1 else { return nil }
        var parts: [Int] = []
        for part in number.split(separator: ".") {
            guard let value = Int(part) else { return nil }
            parts.append(value)
        }
        while parts.last == 0 { parts.removeLast() }
        self.parts = parts
    }

    public static func < (left: VersionNumber, right: VersionNumber) -> Bool {
        left.parts.lexicographicallyPrecedes(right.parts)
    }
}
