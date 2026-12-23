import Foundation

/// Объект JSON, в котором ничего не обещано: поля может не быть, или в нём лежит не то, что ожидалось.
/// Тогда вместо значения `nil`, а остальные поля читаются как обычно.
struct LooseFields: Decodable {
    private let container: KeyedDecodingContainer<Name>

    init(from decoder: any Decoder) throws {
        container = try decoder.container(keyedBy: Name.self)
    }

    func text(_ name: String) -> String? { value(name) }
    func flag(_ name: String) -> Bool? { value(name) }
    func number(_ name: String) -> Double? { value(name) }

    /// Целое число. Дробная часть отбрасывается, слишком большие числа не читаются.
    func whole<Number: FixedWidthInteger>(_ name: String) -> Number? {
        number(name).flatMap { Number(exactly: $0.rounded(.towardZero)) }
    }

    /// Объекты из списка. Всё остальное, что в нём попалось, пропускается.
    func objects(_ name: String) -> [LooseFields] {
        (value(name) as [Item]?)?.compactMap(\.fields) ?? []
    }

    private func value<Value: Decodable>(_ name: String) -> Value? {
        try? container.decode(Value.self, forKey: Name(stringValue: name))
    }

    private struct Name: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    private struct Item: Decodable {
        let fields: LooseFields?

        init(from decoder: any Decoder) throws {
            fields = try? LooseFields(from: decoder)
        }
    }
}
