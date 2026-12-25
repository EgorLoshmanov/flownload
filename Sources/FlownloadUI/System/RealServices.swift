import FlownloadCore
import Foundation

extension ScreenServices {
    /// Владелец и название проекта на GitHub. Появится перед публикацией (задача 22), а до этого о новой версии спрашивать негде.
    private static let repository: String? = nil

    /// Настоящие части приложения.
    /// - Parameters:
    ///   - video: загрузчик, обычно `AppParts().video`.
    ///   - defaults: настройки, которые переживают перезапуск: выбранная папка и показанное напоминание.
    public static func real(video: any VideoService, defaults: UserDefaults = .standard) -> ScreenServices {
        let reminderKey = "rightsReminderShown"
        let memory = FolderMemory(defaults: defaults)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let updateCheck = AppUpdateCheck(currentVersion: version, repository: repository)
        return ScreenServices(
            video: video,
            readLink: LinkReader.videoLink,
            message: \.message,
            folder: { memory.folder },
            askForFolder: { await SystemActions.askForFolder(insteadOf: $0) },
            rememberFolder: memory.remember,
            showInFinder: SystemActions.showInFinder,
            newRelease: updateCheck.newerRelease,
            openPage: SystemActions.openPage,
            wasRightsReminderShown: { defaults.bool(forKey: reminderKey) },
            rememberRightsReminder: { defaults.set(true, forKey: reminderKey) }
        )
    }
}
