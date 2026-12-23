import Foundation
import os

/// Запускает ffmpeg и сообщает, насколько он продвинулся. Пригодится и для соединения картинки со звуком.
public struct FFmpeg: Sendable {
    private let program: ExternalProgram

    public init(program: URL) {
        self.program = ExternalProgram(url: program)
    }

    /// Выполняет команду и ждёт, пока она закончится. Недописанный файл после отмены или ошибки убирает тот, кто вызвал.
    ///
    /// Бросает `CancellationError`, `Problem.diskFull` или `Problem.unexpected`.
    /// - Parameters:
    ///   - arguments: всё, кроме общих параметров (`-nostdin`, `-progress` и подобных): их добавляет сама функция.
    ///     Файл, который уже есть, ffmpeg перезапишет, только если среди параметров есть `-y`.
    ///   - seconds: длительность ролика, от неё считаются проценты. Если не известна, `onProgress` не вызывается.
    ///   - onProgress: доля растёт от 0 до 1, и 1 означает, что файл готов. Оставшееся время известно не сразу.
    public func run(
        _ arguments: [String], seconds: Double?,
        onProgress: @escaping @Sendable (_ fraction: Double, _ secondsLeft: Int?) -> Void
    ) async throws {
        let common = ["-hide_banner", "-nostdin", "-v", "error", "-nostats", "-progress", "pipe:1"]
        let progress = seconds.flatMap(FFmpegProgress.init).map(OSAllocatedUnfairLock.init(initialState:))
        let outcome = try await launch(common + arguments) { line in
            guard case .output(let text) = line else { return }
            // Пока Mac спит, эти часы стоят, поэтому сон не портит оценку скорости.
            let now = ProcessInfo.processInfo.systemUptime
            guard let report = progress?.withLock({ $0.read(text, now: now) }) else { return }
            onProgress(report.fraction, report.secondsLeft)
        }

        // Код ffmpeg — это системная ошибка со знаком минус, от которой остался последний байт.
        if outcome.exitCode == 256 - ENOSPC { throw Problem.diskFull }
        guard outcome.succeeded else {
            let end = outcome.errors.suffix(2000)
            throw Problem.unexpected(details: "ffmpeg завершился с кодом \(outcome.exitCode): \(end)")
        }
        if progress != nil { onProgress(1, 0) }
    }

    /// Узнаёт о файле то, что нужно для преобразования.
    func details(of file: URL) async throws -> MediaDetails {
        // Без выходного файла ffmpeg только рассказывает о входном и выходит с кодом 1. Это не ошибка.
        MediaDetails(report: try await launch(["-hide_banner", "-nostdin", "-i", file.path]).errors)
    }

    private func launch(
        _ arguments: [String], onLine: @escaping @Sendable (ExternalProgram.Line) -> Void = { _ in }
    ) async throws -> ExternalProgram.Outcome {
        do {
            return try await program.run(arguments, onLine: onLine)
        } catch let failure as ExternalProgram.LaunchFailure {
            throw Problem.unexpected(details: "Не удалось запустить \(failure.path): \(failure.reason)")
        }
    }
}

/// Что ffmpeg рассказал о файле.
struct MediaDetails {
    /// Пусто, если длительность в файле не записана.
    let seconds: Double?
    let hasOpusSound: Bool

    init(report: String) {
        // Отступ ровно в два пробела бывает только у сведений о файле. У названия и описания ролика он больше.
        let duration = report.firstMatch(of: /^  Duration: (\d+):(\d+):(\d+\.\d+)/.anchorsMatchLineEndings())
        seconds = duration.flatMap { match in
            guard let hours = Double(match.1), let minutes = Double(match.2), let rest = Double(match.3) else { return nil }
            return hours * 3600 + minutes * 60 + rest
        }
        let sound = report.firstMatch(of: /^  Stream #0:\d+.*: Audio: (\w+)/.anchorsMatchLineEndings())
        hasOpusSound = sound?.1 == "opus"
    }
}

/// Превращает то, что ffmpeg печатает по ходу работы, в долю готового и оставшееся время.
private struct FFmpegProgress {
    private let seconds: Double
    private var fraction = 0.0
    private var remaining = RemainingTime()

    init?(seconds: Double) {
        guard seconds > 0 else { return nil }
        self.seconds = seconds
    }

    mutating func read(_ line: String, now: Double) -> (fraction: Double, secondsLeft: Int?)? {
        // Сколько микросекунд ролика уже записано. Пока не записано ничего, вместо числа стоит «N/A».
        let name = "out_time_us="
        guard line.hasPrefix(name), let written = Double(line.dropFirst(name.count)) else { return nil }
        // Число бывает и меньше прежнего: например, когда звук уже записан целиком, а картинка ещё нет.
        fraction = min(1, max(fraction, written / 1_000_000 / seconds))
        let left = remaining.update(fraction: fraction, now: now)
        // Когда записан последний кадр, файл ещё не готов: ffmpeg переносит оглавление в его начало.
        return (min(fraction, 0.99), left.map { max(1, $0) })
    }
}
