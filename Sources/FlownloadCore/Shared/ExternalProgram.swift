import Foundation

/// Внешняя программа, которую запускает приложение: yt-dlp или ffmpeg.
///
/// Программа и всё, что она запустила сама, образуют отдельную группу процессов.
/// Поэтому при отмене останавливаются все сразу, и в фоне ничего не остаётся.
public struct ExternalProgram: Sendable {
    /// Чем закончилась работа программы.
    public struct Outcome: Equatable, Sendable {
        public let exitCode: Int32
        public let output: String
        public let errors: String

        public var succeeded: Bool { exitCode == 0 }

        public init(exitCode: Int32, output: String, errors: String) {
            self.exitCode = exitCode
            self.output = output
            self.errors = errors
        }
    }

    /// Строка, которую программа напечатала во время работы.
    public enum Line: Equatable, Sendable {
        case output(String)
        case error(String)
    }

    /// Программу не удалось запустить.
    public struct LaunchFailure: Error, Equatable {
        public let path: String
        public let reason: String
    }

    public let url: URL
    public let environment: [String: String]

    /// - Parameter extraEnvironment: переменные окружения вдобавок к обычным.
    public init(url: URL, extraEnvironment: [String: String] = [:]) {
        self.url = url
        self.environment = Self.cleanEnvironment.merging(extraEnvironment) { _, new in new }
    }

    /// Запускает программу и ждёт, пока она закончит. Непустые строки вывода отдаёт сразу, как только они появились.
    ///
    /// Если задачу отменили, останавливает программу вместе со всеми её помощниками и бросает `CancellationError`.
    public func run(
        _ arguments: [String],
        onLine: @escaping @Sendable (Line) -> Void = { _ in }
    ) async throws -> Outcome {
        try Task.checkCancellation()
        let process = try RunningProcess(program: self, arguments: arguments)
        let outcome = await withTaskCancellationHandler {
            await process.waitUntilFinished(onLine: onLine)
        } onCancel: {
            process.stop()
        }
        try Task.checkCancellation()
        return outcome
    }

    /// Программам не видны Homebrew и всё остальное, что установлено на компьютере: приложение берёт только своё.
    private static var cleanEnvironment: [String: String] {
        let kept: Set = ["HOME", "TMPDIR", "USER", "LOGNAME", "http_proxy", "https_proxy", "all_proxy", "no_proxy"]
        var environment = ProcessInfo.processInfo.environment.filter { kept.contains($0.key) }
        environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        environment["LANG"] = "en_US.UTF-8"
        return environment
    }
}

/// Запущенная программа вместе с её помощниками.
private final class RunningProcess: @unchecked Sendable {
    /// Сколько ждать, прежде чем остановить программу силой.
    private static let patience: TimeInterval = 2

    private let number: pid_t
    private let outputPipe: Int32
    private let errorPipe: Int32
    private let lock = NSLock()
    /// Пока значение `true`, номер процесса принадлежит нам и сигнал не попадёт в чужую программу.
    private var ownsNumber = true

    init(program: ExternalProgram, arguments: [String]) throws {
        func failure(_ code: Int32) -> ExternalProgram.LaunchFailure {
            .init(path: program.url.path, reason: String(cString: strerror(code)))
        }

        var output: [Int32] = [-1, -1]
        var errors: [Int32] = [-1, -1]
        guard pipe(&output) == 0 else { throw failure(errno) }
        guard pipe(&errors) == 0 else {
            let code = errno
            output.forEach { close($0) }
            throw failure(code)
        }
        (output + errors).forEach { _ = fcntl($0, F_SETFD, FD_CLOEXEC) }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, output[1], 1)
        posix_spawn_file_actions_adddup2(&actions, errors[1], 2)

        // Своя группа процессов, никаких чужих открытых файлов, обычное поведение сигналов.
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        var allSignals = sigset_t()
        var noSignals = sigset_t()
        sigfillset(&allSignals)
        sigemptyset(&noSignals)
        posix_spawnattr_setsigdefault(&attributes, &allSignals)
        posix_spawnattr_setsigmask(&attributes, &noSignals)
        posix_spawnattr_setpgroup(&attributes, 0)
        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK
        posix_spawnattr_setflags(&attributes, Int16(flags))

        let argumentList = ([program.url.path] + arguments).map { strdup($0) } + [nil]
        let environmentList = program.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argumentList + environmentList).forEach { free($0) } }

        var number: pid_t = 0
        let code = posix_spawn(&number, program.url.path, &actions, &attributes, argumentList, environmentList)
        close(output[1])
        close(errors[1])
        guard code == 0 else {
            close(output[0])
            close(errors[0])
            throw failure(code)
        }
        self.number = number
        outputPipe = output[0]
        errorPipe = errors[0]
    }

    /// Просит программу и её помощников завершиться, а если они не слушаются, останавливает силой.
    func stop() {
        signalFamily(SIGTERM)
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.patience) { self.signalFamily(SIGKILL) }
    }

    func waitUntilFinished(onLine: @escaping @Sendable (ExternalProgram.Line) -> Void) async -> ExternalProgram.Outcome {
        await withCheckedContinuation { continuation in
            Thread.detachNewThread { continuation.resume(returning: self.readUntilFinished(onLine: onLine)) }
        }
    }

    private func readUntilFinished(onLine: (ExternalProgram.Line) -> Void) -> ExternalProgram.Outcome {
        var output = CollectedText()
        var errors = CollectedText()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        var openPipes = [outputPipe, errorPipe]
        var exited = false
        // Сколько раз подряд после завершения программы в потоках было пусто.
        var silence = 0

        while !openPipes.isEmpty, silence < 10 {
            var polled = openPipes.map { pollfd(fd: $0, events: Int16(POLLIN), revents: 0) }
            let ready = poll(&polled, nfds_t(polled.count), 100)
            if !exited, hasExited(waiting: false) {
                exited = true
                signalFamily(SIGKILL)
            }
            if exited, ready == 0 { silence += 1 }

            for pipe in polled where pipe.revents != 0 {
                let count = read(pipe.fd, &buffer, buffer.count)
                if count > 0 {
                    silence = 0
                    if pipe.fd == outputPipe {
                        output.append(buffer[..<count]) { onLine(.output($0)) }
                    } else {
                        errors.append(buffer[..<count]) { onLine(.error($0)) }
                    }
                } else if count == 0 || (errno != EINTR && errno != EAGAIN) {
                    close(pipe.fd)
                    openPipes.removeAll { $0 == pipe.fd }
                }
            }
        }
        openPipes.forEach { close($0) }
        output.finish { onLine(.output($0)) }
        errors.finish { onLine(.error($0)) }

        if !exited {
            _ = hasExited(waiting: true)
            signalFamily(SIGKILL)
        }
        waitForHelpers()
        return .init(exitCode: releaseNumber(), output: output.text, errors: errors.text)
    }

    /// Проверяет, завершилась ли программа, но её номер пока оставляет за нами.
    private func hasExited(waiting: Bool) -> Bool {
        var info = siginfo_t()
        while waitid(P_PID, id_t(number), &info, WEXITED | WNOWAIT | (waiting ? 0 : WNOHANG)) == -1 {
            if errno != EINTR { return true }
        }
        return info.si_pid == number
    }

    /// Ждёт, пока остановленные помощники исчезнут из списка процессов. Обычно на это уходят миллисекунды.
    private func waitForHelpers() {
        var family = [pid_t](repeating: 0, count: 64)
        let deadline = Date(timeIntervalSinceNow: Self.patience)
        while Date.now < deadline {
            let count = proc_listpgrppids(number, &family, Int32(family.count * MemoryLayout<pid_t>.size))
            if count <= 0 || family.prefix(Int(count)).allSatisfy({ $0 == number }) { return }
            usleep(500)
        }
    }

    /// Отпускает номер процесса и возвращает код завершения. Если программу остановил сигнал, это 128 плюс его номер.
    private func releaseNumber() -> Int32 {
        lock.withLock { ownsNumber = false }
        var status: Int32 = 0
        while waitpid(number, &status, 0) == -1, errno == EINTR {}
        let signal = status & 0x7F
        return signal == 0 ? (status >> 8) & 0xFF : 128 + signal
    }

    private func signalFamily(_ signal: Int32) {
        lock.withLock {
            if ownsNumber { kill(-number, signal) }
        }
    }
}

/// Собирает вывод целиком и по ходу дела делит его на строки. Строки заканчиваются переводом строки или возвратом каретки.
private struct CollectedText {
    private var all: [UInt8] = []
    private var unfinishedLine: [UInt8] = []

    var text: String { String(decoding: all, as: UTF8.self) }

    mutating func append(_ chunk: ArraySlice<UInt8>, onLine: (String) -> Void) {
        all += chunk
        var rest = chunk
        while let end = rest.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            unfinishedLine += rest[..<end]
            finish(onLine: onLine)
            rest = rest[(end + 1)...]
        }
        unfinishedLine += rest
    }

    mutating func finish(onLine: (String) -> Void) {
        if !unfinishedLine.isEmpty { onLine(String(decoding: unfinishedLine, as: UTF8.self)) }
        unfinishedLine = []
    }
}
