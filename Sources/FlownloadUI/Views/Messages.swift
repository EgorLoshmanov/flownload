import FlownloadCore
import SwiftUI

/// Приглашение вставить ссылку.
struct Invitation: View {
    @Environment(\.appLanguage) private var language

    var body: some View {
        ContentUnavailableView {
            Label { Text(ScreenTexts.invitation, in: language) } icon: { Image(systemName: "link") }
        } description: {
            Text(ScreenTexts.whichLinks, in: language)
        }
        .messageHeight()
    }
}

/// Приложение получает сведения о видео.
struct LookupProgress: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel

    var body: some View {
        VStack(spacing: 12) {
            ProgressView().accessibilityHidden(true)
            Text(ScreenTexts.lookingUp, in: language).foregroundStyle(.secondary)
            Button { model.cancel() } label: { Text(ScreenTexts.cancel, in: language) }
                .keyboardShortcut(.cancelAction)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity)
        .messageHeight()
    }
}

/// Ссылка не подошла, или узнать о видео ничего не удалось.
struct FailureMessage: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel
    let failure: ScreenModel.Failure

    var body: some View {
        ContentUnavailableView {
            Label { Text(failure.message.title, in: language) } icon: { Image(systemName: failure.problem.symbol) }
        } description: {
            Text(failure.message.advice, in: language)
        } actions: {
            if failure.canRetry {
                Button { model.retry() } label: { Text(ScreenTexts.retry, in: language) }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
        .messageHeight()
    }
}

/// Напоминание о правах: его видно один раз, при первом запуске.
struct RightsReminder: View {
    @Environment(\.appLanguage) private var language
    let model: ScreenModel

    var body: some View {
        ContentUnavailableView {
            Label { Text(ScreenTexts.rightsTitle, in: language) } icon: { Image(systemName: "c.circle") }
        } description: {
            Text(ScreenTexts.rightsDetails, in: language)
        } actions: {
            Button { model.hideRightsReminder() } label: { Text(ScreenTexts.understood, in: language) }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
        // Столько же занимает первый экран вместе с полем для ссылки, поэтому после «Понятно» окно не дёргается.
        .frame(minHeight: 304)
    }
}

private extension View {
    /// Обычно высота у всех сообщений одна, чтобы окно не дёргалось, пока одно сменяет другое.
    func messageHeight() -> some View {
        frame(minHeight: 220)
    }
}

private extension Problem {
    var symbol: String {
        switch self {
        case .noLink, .otherSite, .playlist, .notVideo: "link"
        case .unavailable, .ageRestricted, .membersOnly, .paid, .blockedInCountry: "video.slash"
        case .privateVideo: "lock"
        case .live: "dot.radiowaves.left.and.right"
        case .noInternet: "wifi.slash"
        case .diskFull, .folderUnavailable, .botCheck, .unexpected: "exclamationmark.triangle"
        }
    }
}
