import Foundation
import Testing

@testable import FlownloadCore

/// Оставшееся время: ему можно верить, и оно не скачет. Часы здесь подставные, поэтому тесты не ждут.
struct RemainingTimeTests {
    struct Moment {
        /// Сколько прошло с начала.
        let passed: Double
        /// Сколько осталось на самом деле.
        let truth: Double
        /// Что показывает приложение.
        let shown: Int?

        /// На сколько секунд ошиблось приложение.
        var error: Double { shown.map { abs(Double($0) - truth) } ?? .infinity }
    }

    @Test("В первые мгновения молчит, а потом почти не ошибается")
    func waitsAndThenTellsTheTruth() {
        let work = watch { _ in 1.0 / 120 }

        #expect(work.prefix { $0.passed < 2 }.allSatisfy { $0.shown == nil })
        #expect(work.filter { $0.passed > 5 }.allSatisfy { $0.error <= 1.5 })
    }

    @Test("Пока программа только запускалась, работа не шла. Оценку это не портит")
    func ignoresSlowStart() {
        let work = watch(from: 5) { _ in 1.0 / 120 }

        #expect(work.filter { $0.passed > 10 }.allSatisfy { $0.error <= 1.5 })
    }

    @Test("Если скорость всё время немного меняется, оставшееся время только убывает")
    func doesNotJump() {
        // Скорость гуляет на 15% в обе стороны.
        let work = watch { 1.0 / 120 * (1 + 0.15 * sin($0 * 7) * cos($0 * 3)) }

        let shown = work.compactMap(\.shown)
        #expect(zip(shown, shown.dropFirst()).allSatisfy { $0 >= $1 })
        #expect(work.filter { $0.passed > 10 }.allSatisfy { $0.error < max($0.truth * 0.1, 1.5) })
    }

    @Test("Если работа стала вдвое медленнее, через минуту это учтено, а время меняется плавно")
    func followsRealSlowdown() {
        let work = watch { $0 < 100 ? 1.0 / 300 : 1.0 / 600 }

        let shown = work.compactMap(\.shown)
        #expect(zip(shown, shown.dropFirst()).allSatisfy { $1 - $0 <= 3 })
        #expect(work.filter { $0.passed > 170 }.allSatisfy { $0.error < max($0.truth * 0.2, 1.5) })
    }

    @Test("Короткая остановка не превращает минуты в часы")
    func survivesPause() {
        let work = watch { (100..<115).contains($0) ? 0 : 1.0 / 300 }

        #expect(work.filter { $0.passed > 5 }.allSatisfy { $0.error < max($0.truth, 1.5) })
    }

    /// Проходит всю работу от начала до конца. О ходе программа сообщает дважды в секунду.
    /// - Parameters:
    ///   - start: сколько секунд прошло до первого сообщения
    ///   - speed: какая доля работы делается за секунду. Может зависеть от того, сколько секунд прошло.
    private func watch(from start: Double = 0.5, speed: (Double) -> Double) -> [Moment] {
        var remaining = RemainingTime()
        var (passed, fraction) = (start, 0.0)
        var seen: [(passed: Double, shown: Int?)] = []
        while fraction < 1 {
            seen.append((passed, remaining.update(fraction: fraction, now: 1000 + passed)))
            fraction += speed(passed) * 0.5
            passed += 0.5
        }
        return seen.map { Moment(passed: $0.passed, truth: passed - $0.passed, shown: $0.shown) }
    }
}
