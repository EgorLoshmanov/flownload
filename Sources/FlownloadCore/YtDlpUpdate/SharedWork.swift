/// Одна работа на всех, кто попросил о ней одновременно.
actor SharedWork<Value: Sendable> {
    private var task: Task<Value, Never>?
    /// Сколько вызовов ждут результата.
    private(set) var waiting = 0

    /// Начинает работу или присоединяется к той, что уже идёт.
    ///
    /// Если этот вызов отменили, сразу возвращает `nil`, а работа продолжается для остальных. Последний отменённый
    /// останавливает её и ждёт, пока она уберёт за собой.
    func result(of work: @escaping @Sendable () async -> Value) async -> Value? {
        if Task.isCancelled { return nil }
        let running: Task<Value, Never>
        if let task {
            running = task
        } else {
            running = Task(operation: work)
            task = running
            waiting = 0
        }
        waiting += 1

        if let value = await running.valueUnlessCancelled {
            if task == running { task = nil }
            return value
        }
        // Сюда попадает только отменённый вызов.
        guard task == running else { return nil }
        waiting -= 1
        if waiting > 0 { return nil }
        task = nil
        running.cancel()
        return await running.value
    }
}

extension Task where Failure == Never {
    /// Результат задачи или `nil`, если раньше отменили того, кто его ждёт. На саму задачу это не влияет.
    fileprivate var valueUnlessCancelled: Success? {
        get async {
            let (results, continuation) = AsyncStream.makeStream(of: Success.self)
            Task<Void, Never> {
                continuation.yield(await value)
                continuation.finish()
            }
            return await results.first { _ in true }
        }
    }
}
