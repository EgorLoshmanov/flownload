import FlownloadCore
import Foundation

extension ScreenServices {
    /// Учебный режим: всё можно нажать, но видео выдуманные, а в интернет приложение не обращается.
    public static func demo(in language: AppLanguage = .preferred()) -> ScreenServices {
        let reminderKey = "DemoRightsReminderShown"
        var folder = URL.downloadsDirectory
        return ScreenServices(
            video: DemoVideoService(language: language),
            readLink: demoLink,
            message: DemoTexts.message,
            folder: { folder },
            askForFolder: { await SystemActions.askForFolder(insteadOf: $0, in: language) },
            rememberFolder: { folder = $0 },
            showInFinder: SystemActions.showInFinder,
            newRelease: {
                try? await Task.sleep(for: .seconds(3))
                return AppRelease(version: "1.1.0", page: URL(string: "https://github.com")!)
            },
            openPage: SystemActions.openPage,
            wasRightsReminderShown: { UserDefaults.standard.bool(forKey: reminderKey) },
            rememberRightsReminder: { UserDefaults.standard.set(true, forKey: reminderKey) }
        )
    }

    /// Упрощённое распознавание ссылок. Настоящее, со всеми видами ссылок, живёт в FlownloadCore.
    public static func demoLink(in text: String) throws -> VideoLink {
        guard text.contains(/https?:\/\/|youtu/) else { throw Problem.noLink }
        guard text.contains(/youtube\.com|youtu\.be/) else { throw Problem.otherSite }
        guard let match = text.firstMatch(of: /(?:v=|youtu\.be\/|shorts\/)([A-Za-z0-9_-]{11})/) else {
            throw text.contains("list=") ? Problem.playlist : Problem.notVideo
        }
        return VideoLink(videoID: String(match.1))
    }

    /// Учебное сообщение об ошибке.
    public static func demoMessage(for problem: Problem) -> ProblemMessage {
        DemoTexts.message(for: problem)
    }
}
