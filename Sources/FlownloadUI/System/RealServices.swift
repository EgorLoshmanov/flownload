import FlownloadCore
import Foundation

extension ScreenServices {
    /// Настоящие части приложения.
    /// - Parameters:
    ///   - video: загрузчик, обычно `AppParts().video`.
    ///   - defaults: настройки, которые переживают перезапуск: выбранная папка и показанное напоминание.
    public static func real(video: any VideoService, defaults: UserDefaults = .standard) -> ScreenServices {
        let reminderKey = "rightsReminderShown"
        let memory = FolderMemory(defaults: defaults)
        return ScreenServices(
            video: video,
            readLink: LinkReader.videoLink,
            message: \.message,
            folder: { memory.folder },
            askForFolder: { await SystemActions.askForFolder(insteadOf: $0) },
            rememberFolder: memory.remember,
            showInFinder: SystemActions.showInFinder,
            newRelease: updateCheck(of: .main).newerRelease,
            openPage: SystemActions.openPage,
            wasRightsReminderShown: { defaults.bool(forKey: reminderKey) },
            rememberRightsReminder: { defaults.set(true, forKey: reminderKey) }
        )
    }

    /// Проверка новой версии. Номер версии и страница на GitHub записаны в Info.plist приложения, в тестах их нет.
    static func updateCheck(of app: Bundle, releases: GitHubReleases = GitHubReleases()) -> AppUpdateCheck {
        AppUpdateCheck(
            currentVersion: app.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
            repository: app.object(forInfoDictionaryKey: "FlownloadRepository") as? String,
            releases: releases
        )
    }
}
