import Foundation

/// Считает, сколько осталось, по тому, как быстро растёт доля готового. Подойдёт и для загрузки.
struct RemainingTime {
    /// Столько секунд оценка ещё ненадёжна, и показывать её рано.
    private static let warmUp = 3.0
    /// За столько секунд забывается прежняя скорость.
    private static let memory = 45.0
    /// За столько секунд показанное время подтягивается к новой оценке.
    private static let smoothing = 5.0

    private var first: (fraction: Double, time: Double)?
    private var last = (fraction: 0.0, time: 0.0)
    /// Сколько сделано за последнее время и сколько секунд на это ушло.
    private var recent = (fraction: 0.0, seconds: 0.0)
    private var shown: Double?

    /// - Parameters:
    ///   - fraction: доля готового, не уменьшается
    ///   - now: время в секундах по любым часам, которые не идут назад
    /// - Returns: сколько секунд осталось. Пусто, пока это непонятно.
    mutating func update(fraction: Double, now: Double) -> Int? {
        guard let first else {
            first = (fraction, now)
            last = (fraction, now)
            return nil
        }
        let passed = now - last.time
        let kept = exp(-passed / Self.memory)
        recent = (recent.fraction * kept + fraction - last.fraction, recent.seconds * kept + passed)
        last = (fraction, now)
        guard now - first.time >= Self.warmUp, fraction > first.fraction else { return nil }

        // Если работа ненадолго встала, минуты не должны превратиться в часы.
        let average = (fraction - first.fraction) / (now - first.time)
        let speed = max(recent.fraction / recent.seconds, average / 2)
        let estimate = (1 - fraction) / speed
        // Показанное время идёт само, как часы, и лишь понемногу подтягивается к новой оценке. Поэтому оно не скачет.
        let ticking = shown.map { max(0, $0 - passed) } ?? estimate
        let next = estimate + (ticking - estimate) * exp(-passed / Self.smoothing)
        shown = next
        return Int(next.rounded(.up))
    }
}
