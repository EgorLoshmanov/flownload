import Foundation

/// Откуда берутся свежие версии yt-dlp и чьей подписи верить.
///
/// Приложению доступен только официальный источник. Подставить другой адрес или ключ могут лишь тесты.
struct YtDlpSource: Sendable {
    var releases = GitHubReleases()
    /// Здесь у каждого выпуска своя папка с файлами.
    var files = URL(string: "https://github.com/yt-dlp/yt-dlp/releases/download")!
    /// Открытый ключ RSA, записан по правилам PKCS#1.
    var key = YtDlpSource.officialKey
    /// Сколько секунд сервер может молчать. На всю загрузку предела нет: связь бывает медленной.
    var silence: TimeInterval = 30
    /// Сколько ждать ответа от новой программы. При первом запуске macOS проверяет её около 8 секунд.
    var trialLimit: Duration = .seconds(120)

    /// Ключ авторов yt-dlp, такой же, как в файле public.key на их странице.
    /// Отпечаток: AC0C BBE6 848D 6A87 3464 AF4E 57CF 6593 3B5A 7581.
    private static let officialKey = Data(base64Encoded: """
        MIICCgKCAgEA9Kxfc4xjwLdLYZbeQtXm83HAFV+zW9b/nqkI5PlhGXUxE1QoN1gDOZ4AK5R3Zv32as1IDvqQGKwetBinoO331A3/
        ktFxShGXXkS2HgGqqioUom1WpQ47zgTs7bt1utOxyxE0AKgO8Ez7iLdlqpqS+tDSHMq9uy8apoHTd5jb2doizvmz9Jykfwvj4BPR
        +MrcsA2tdszMej5mQp1Tjjrul2RBZnVMcXUPXxQ6nfS3ASmNiwznEmKNbGmNGFomVh7c1aGbtZDs450uRY6v8gRySyJgx+6TcR5u
        7Pz52rq6ZkBbQxa7pLftpYQ56SlJhq/yP9yB6h/1/vZz6EuLoqkOR6W5QfASvuFn6WohIO+S577jj32SDymMl2v9AO0KIzMIDqw/
        PKM0/lQpCpJCfoo12e4BzY5nAWlHSiu3wyBDmCOty8nOkFpBkE4oBX30lF1hwwjvWlzYT93o6hVoBjLQlLK25HCZFrlmO6uQEcv9
        OR20jNyuA1PXqrZ8ZoldVkPJ17iPSYCUEb4eT05J8uS7cas3Jqr1jvU4xwW67NeATxDvX3F8Si/whQW81w0r7wIAK3aqpTKJ3EP8
        onE5Xy+qsyfBChYqlteEDE3QJ+krrmU6HVwk4iJ8KE+1o47hTyinb3x9Rj+G56nc058y8QkgyBLX8nz7CF/vRiOyZJP82Y0CAwEA
        AQ==
        """, options: .ignoreUnknownCharacters)!
}
