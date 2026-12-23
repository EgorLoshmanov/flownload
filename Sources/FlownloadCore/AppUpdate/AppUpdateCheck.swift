/// Проверяет, не вышла ли новая версия Flownload.
public struct AppUpdateCheck: Sendable {
    private let currentVersion: String
    private let repository: String?
    private let releases: GitHubReleases

    /// - Parameter repository: владелец и название проекта. Пусто, пока приложение не опубликовано: тогда запросов нет.
    public init(currentVersion: String, repository: String?, releases: GitHubReleases = GitHubReleases()) {
        self.currentVersion = currentVersion
        self.repository = repository
        self.releases = releases
    }

    /// Новая версия, если она есть. Нет интернета, странный ответ, та же или более старая версия — `nil`, без ошибок.
    public func newerRelease() async -> AppRelease? {
        guard let repository, let current = VersionNumber(currentVersion),
              let release = try? await releases.latest(of: repository),
              let latest = VersionNumber(release.version), latest > current
        else { return nil }
        return release
    }
}
