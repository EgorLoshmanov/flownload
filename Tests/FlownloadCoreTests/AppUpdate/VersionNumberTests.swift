import FlownloadCore
import Testing

/// Признаки 9.1 и 9.2: приложение верно определяет, какая версия новее.
struct VersionNumberTests {
    @Test(arguments: [
        ("1.9.0", "1.10.0"),
        ("1.9", "1.10.0"),
        ("1.2", "1.2.1"),
        ("0.9.9", "1"),
        ("1.9.9", "v2.0.0"),
        ("2025.12.31", "2026.01.01"),
        ("2026.12.12", "2026.12.12.232815"),
    ])
    func newerVersionIsGreater(older: String, newer: String) throws {
        let older = try #require(VersionNumber(older))
        let newer = try #require(VersionNumber(newer))
        #expect(older < newer)
        #expect(!(newer < older))
        #expect(older != newer)
    }

    @Test(arguments: [
        ("1.2", "1.2.0"),
        ("1", "1.0.0"),
        ("v1.2.0", "1.2.0"),
        ("2026.01.05", "2026.1.5"),
        ("0", "0.0"),
    ])
    func sameVersionCanBeWrittenDifferently(one: String, other: String) throws {
        let one = try #require(VersionNumber(one))
        let other = try #require(VersionNumber(other))
        #expect(one == other)
        #expect(!(one < other))
        #expect(!(other < one))
    }

    @Test("Тестовый выпуск, случайный текст и слишком большое число — не номера версий", arguments: [
        "1.2.0-beta", "v1.2.0-rc.1", "1.2.0b1", "nightly", "",
        "v", "vv1.2", ".", "1.", ".2", "1..2", "-1.2", "+1.2", "1.+2", "1,2", " 1.2", "1.2\n", "١.٢",
        "1.99999999999999999999",
    ])
    func everythingElseIsNotAVersion(text: String) {
        #expect(VersionNumber(text) == nil)
    }
}
