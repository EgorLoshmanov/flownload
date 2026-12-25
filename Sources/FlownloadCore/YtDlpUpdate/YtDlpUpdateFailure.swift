import Foundation

/// Почему свежая версия не поставилась. Пишется для разработчика: человеку об этом не сообщают.
struct YtDlpUpdateFailure: Error {
    let reason: String

    init(reason: String) {
        self.reason = reason
    }

    /// Коротко описывает любую ошибку. Путей к файлам здесь нет: в них бывает имя человека.
    init(_ error: any Error) {
        switch error {
        case let failure as YtDlpUpdateFailure:
            reason = failure.reason
        case let failure as ExternalProgram.LaunchFailure:
            reason = "\(URL(filePath: failure.path).lastPathComponent) did not start: \(failure.reason)"
        case let failure as GitHubReleases.NoRelease:
            reason = "no release page: status \(failure.status ?? 0)"
        case let error as URLError:
            reason = "URLError \(error.code.rawValue)"
        default:
            // У ошибок Foundation суть лежит внутри. Например, NSPOSIXErrorDomain 28 значит, что кончилось место.
            let error = error as NSError
            let cause = error.underlyingErrors.first.map { $0 as NSError } ?? error
            reason = "\(cause.domain) \(cause.code)"
        }
    }
}
