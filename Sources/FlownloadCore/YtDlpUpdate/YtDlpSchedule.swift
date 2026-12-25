/// Обновляет yt-dlp при запуске приложения и потом раз в сутки. Если не вышло, пробует снова через час.
struct YtDlpSchedule: Sendable {
    private let update: @Sendable () async -> YtDlpUpdateResult
    /// Обычные паузы на время сна Mac останавливаются. Эти нет: сутки пройдут и у спящего.
    var sleep: @Sendable (Duration) async throws -> Void = {
        try await Task.sleep(for: $0, tolerance: .seconds(60), clock: .continuous)
    }

    init(update: @escaping @Sendable () async -> YtDlpUpdateResult) {
        self.update = update
    }

    /// Работает, пока задачу не отменят.
    func run() async {
        while true {
            let hours = if case .failed = await update() { 1 } else { 24 }
            do { try await sleep(.seconds(hours * 3600)) } catch { return }
        }
    }
}
