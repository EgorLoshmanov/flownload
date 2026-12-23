import FlownloadCore
import Foundation
import Testing

/// Признаки 1.1 и 1.2: из каких ссылок приложение берёт видео и что отвечает на остальные.
/// Коды видео и плейлиста взяты из docs/test-videos.md.
struct LinkReaderTests {
    @Test("Каждый вид ссылки из docs/test-videos.md открывает своё видео", arguments: [
        ("https://www.youtube.com/watch?v=SkVqJ1SGeL0", "SkVqJ1SGeL0"),
        ("https://youtu.be/SkVqJ1SGeL0", "SkVqJ1SGeL0"),
        ("https://www.youtube.com/shorts/-kxepo4v5ng", "-kxepo4v5ng"),
        ("https://www.youtube.com/watch?v=SkVqJ1SGeL0&t=60s", "SkVqJ1SGeL0"),
        ("https://youtu.be/SkVqJ1SGeL0?t=60", "SkVqJ1SGeL0"),
        ("https://www.youtube.com/watch?v=SkVqJ1SGeL0&list=PL6B3937A5D230E335&index=10", "SkVqJ1SGeL0"),
        ("https://youtu.be/SkVqJ1SGeL0?list=PL6B3937A5D230E335", "SkVqJ1SGeL0"),
    ])
    func opensTheRightVideo(link: String, code: String) throws {
        #expect(try LinkReader.videoLink(in: link) == VideoLink(videoID: code))
    }

    @Test("Адрес любого вида понятен с https, с http и без них", arguments: ["https://", "http://", ""], [
        "www.youtube.com/watch?v=",
        "youtube.com/watch?v=",
        "m.youtube.com/watch?v=",
        "music.youtube.com/watch?v=",
        "youtu.be/",
        "www.youtube.com/shorts/",
        "m.youtube.com/shorts/",
        "www.youtube.com/live/",
        "www.youtube.com/embed/",
        "www.youtube-nocookie.com/embed/",
        "youtube-nocookie.com/embed/",
        "www.youtube.com/v/",
    ])
    func knowsEveryKindOfAddress(scheme: String, address: String) throws {
        #expect(try LinkReader.videoLink(in: scheme + address + "-kxepo4v5ng").videoID == "-kxepo4v5ng")
        #expect(try LinkReader.videoLink(in: scheme + address + "SkVqJ1SGeL0").videoID == "SkVqJ1SGeL0")
    }

    @Test("Параметры могут стоять в любом порядке", arguments: [
        "https://www.youtube.com/watch?app=desktop&v=SkVqJ1SGeL0",
        "https://www.youtube.com/watch?t=60s&v=SkVqJ1SGeL0&si=Qx7-Zk3_aB1cD2eF",
        "https://www.youtube.com/watch?list=PL6B3937A5D230E335&index=10&v=SkVqJ1SGeL0",
        "https://www.youtube.com/watch?feature=youtu.be&v=SkVqJ1SGeL0#t=1m",
        "https://www.youtube.com/watch?rv=-kxepo4v5ng&v=SkVqJ1SGeL0",
        "https://www.youtube.com/watch?ab_channel=Канал+Кино&v=SkVqJ1SGeL0",
        "https://www.youtube.com/watch?embeds_referring_euri=https%3A%2F%2Fexample.com%2F&v=SkVqJ1SGeL0",
        "https://youtu.be/SkVqJ1SGeL0?si=Qx7-Zk3_aB1cD2eF&t=60",
        "https://www.youtube.com/shorts/SkVqJ1SGeL0?app=desktop&si=Qx7-Zk3_aB1cD2eF",
        // Так выглядит ссылка, скопированная из кода страницы.
        "https://www.youtube.com/watch?v=SkVqJ1SGeL0&amp;t=60s",
        "https://www.youtube.com/watch?list=PL6B3937A5D230E335&amp;index=10&amp;v=SkVqJ1SGeL0",
    ])
    func acceptsParametersInAnyOrder(link: String) throws {
        #expect(try LinkReader.videoLink(in: link).videoID == "SkVqJ1SGeL0")
    }

    @Test("Мелочи в записи адреса не мешают", arguments: [
        "HTTPS://WWW.YouTube.COM/watch?v=SkVqJ1SGeL0",
        "Youtu.be/SkVqJ1SGeL0",
        "https://www.youtube.com:443/watch?v=SkVqJ1SGeL0",
        "https://www.youtube.com/watch/?v=SkVqJ1SGeL0",
        "https://www.youtube.com//shorts/SkVqJ1SGeL0/",
        "//www.youtube.com/embed/SkVqJ1SGeL0",
        "https://https://youtu.be/SkVqJ1SGeL0",
        "https://www.youtube.com/watch?v=SkVqJ1SGeL0?t=60",
    ])
    func forgivesSmallThings(link: String) throws {
        #expect(try LinkReader.videoLink(in: link).videoID == "SkVqJ1SGeL0")
    }

    @Test("Вокруг ссылки могут быть слова, пробелы и знаки препинания", arguments: [
        ("  \t", "\n\n"),
        ("\r\n", "\r\n"),
        ("\u{00A0}\u{200B}", "\u{00A0}\u{FEFF}"),
        ("Смотри ", " вечером"),
        ("Смотри: ", ", это смешно."),
        ("Видео:", "."),
        ("Ссылка=", "!"),
        ("Название.\n", "?"),
        ("- ", ";"),
        ("-", "-"),
        ("—", "—"),
        ("(", ")"),
        ("[Видео](", ")."),
        ("<", ">"),
        ("{", "}"),
        ("\"", "\""),
        ("'", "'"),
        ("«", "»,"),
        ("„", "“"),
        ("“", "”"),
        ("`", "`"),
        ("*", "*"),
        ("_", "_"),
        ("|", "|"),
        ("👉", "👈🏻"),
        ("1️⃣", "\u{FE0F}"),
        ("и/или: ", "…"),
        ("почта ivan@example.com, файл отчёт.pdf, ", " и ещё"),
    ], [
        "https://youtu.be/SkVqJ1SGeL0",
        "youtu.be/SkVqJ1SGeL0",
        "www.youtube.com/watch?v=SkVqJ1SGeL0",
        "https://www.youtube.com/watch?list=PL6B3937A5D230E335&v=SkVqJ1SGeL0",
    ])
    func findsLinkInsideText(around: (before: String, after: String), link: String) throws {
        #expect(try LinkReader.videoLink(in: around.before + link + around.after).videoID == "SkVqJ1SGeL0")
    }

    @Test("Слово может прилипнуть к ссылке", arguments: [
        "Смешное видеоhttps://youtu.be/SkVqJ1SGeL0",
        "Смешное видео.https://youtu.be/SkVqJ1SGeL0Смотри",
        "Смотриwww.youtube.com/watch?v=SkVqJ1SGeL0",
    ])
    func findsLinkGluedToWords(text: String) throws {
        #expect(try LinkReader.videoLink(in: text).videoID == "SkVqJ1SGeL0")
    }

    @Test("Код для вставки на сайт, который предлагает YouTube")
    func findsLinkInEmbedCode() throws {
        let code = """
            <iframe width="560" height="315" src="https://www.youtube.com/embed/SkVqJ1SGeL0?si=Qx7-Zk3_aB1cD2eF" \
            title="YouTube video player" frameborder="0" allow="accelerometer; autoplay; web-share" allowfullscreen></iframe>
            """
        #expect(try LinkReader.videoLink(in: code).videoID == "SkVqJ1SGeL0")
    }

    @Test("Из нескольких ссылок берётся первая ссылка на видео", arguments: [
        "https://youtu.be/SkVqJ1SGeL0 https://youtu.be/-kxepo4v5ng",
        "https://youtu.be/SkVqJ1SGeL0https://youtu.be/-kxepo4v5ng",
        "https://www.youtube.com/watch?v=SkVqJ1SGeL0https://www.youtube.com/watch?v=-kxepo4v5ng",
        "https://vimeo.com/76979871\nhttps://youtu.be/SkVqJ1SGeL0",
        "vimeo.com/76979871,youtu.be/SkVqJ1SGeL0",
        "[Канал](https://www.youtube.com/@BlenderStudio),[видео](https://youtu.be/SkVqJ1SGeL0)",
        "https://www.youtube.com/playlist?list=PL6B3937A5D230E335 и https://youtu.be/SkVqJ1SGeL0",
        "https://youtu.be/SkVq https://youtu.be/SkVqJ1SGeL0",
    ])
    func takesTheFirstVideo(text: String) throws {
        #expect(try LinkReader.videoLink(in: text).videoID == "SkVqJ1SGeL0")
    }

    @Test("Код видео — первые 11 знаков", arguments: [
        "https://youtu.be/SkVqJ1SGeL0abc",
        "https://www.youtube.com/watch?v=SkVqJ1SGeL0_-9&t=60s",
        "https://www.youtube.com/shorts/SkVqJ1SGeL0&feature=share",
        "https://www.youtube.com/embed/SkVqJ1SGeL0/abc",
    ])
    func dropsEverythingAfterTheCode(link: String) throws {
        #expect(try LinkReader.videoLink(in: link).videoID == "SkVqJ1SGeL0")
    }

    @Test("В коде меньше 11 знаков: ссылка неверная", arguments: [
        "https://youtu.be/SkVqJ1SGeL",
        "https://youtu.be/SkVqJ1/SGeL0",
        "https://www.youtube.com/watch?v=",
        "https://www.youtube.com/watch?v=SkVqJ1S…",
        "https://www.youtube.com/watch?v=SkVq&list=PL6B3937A5D230E335",
        "https://www.youtube.com/shorts/-kxepo4",
        "www.youtube.com/live/SkVq",
    ])
    func rejectsShortCode(link: String) {
        #expect(throws: Problem.unavailable) { try LinkReader.videoLink(in: link) }
    }

    @Test("Целый плейлист", arguments: [
        "https://www.youtube.com/playlist?list=PL6B3937A5D230E335",
        "youtube.com/playlist?list=PL6B3937A5D230E335&si=Qx7-Zk3_aB1cD2eF",
        "https://music.youtube.com/playlist?list=PL6B3937A5D230E335",
        "Плейлист: https://m.youtube.com/playlist?app=desktop&amp;list=PL6B3937A5D230E335.",
        "https://www.youtube.com/watch?list=PL6B3937A5D230E335",
        "https://www.youtube.com/watch?v=&list=PL6B3937A5D230E335",
        // Плейлист, встроенный в чужую страницу. В слове videoseries тоже 11 знаков.
        "https://www.youtube.com/embed/videoseries?list=PL6B3937A5D230E335",
    ])
    func recognizesPlaylist(link: String) {
        #expect(throws: Problem.playlist) { try LinkReader.videoLink(in: link) }
    }

    @Test("Другие страницы YouTube", arguments: [
        "https://www.youtube.com",
        "https://www.youtube.com/",
        "youtube.com",
        "Зайди на youtube.com.",
        "https://youtu.be/",
        "youtu.be",
        "https://www.youtube.com/@BlenderStudio",
        "https://www.youtube.com/@BlenderStudio/shorts",
        "https://www.youtube.com/@BlenderStudio/live",
        "https://www.youtube.com/channel/UCSMOQeBJ2RAnuFungnQOxLg",
        "https://www.youtube.com/c/BlenderFoundation",
        "https://www.youtube.com/user/BlenderFoundation",
        "https://www.youtube.com/results?search_query=blender",
        "https://www.youtube.com/results?search_query=watch?v=SkVqJ1SGeL0",
        "https://www.youtube.com/clip/UgkxSkVqJ1SGeL0kxepo4v5ngSkVqJ1SGeL0",
        "https://www.youtube.com/post/UgkxSkVqJ1SGeL0kxepo4v5ngSkVqJ1SGeL0",
        "https://www.youtube.com/feed/subscriptions",
        "https://www.youtube.com/shorts/",
        "https://www.youtube.com/watch",
        // Эфир канала, встроенный в чужую страницу. В слове live_stream тоже 11 знаков.
        "https://www.youtube.com/embed/live_stream?channel=UCSMOQeBJ2RAnuFungnQOxLg",
    ])
    func recognizesOtherPagesOfYouTube(link: String) {
        #expect(throws: Problem.notVideo) { try LinkReader.videoLink(in: link) }
    }

    @Test("Другие сайты", arguments: [
        "https://commons.wikimedia.org/wiki/File:Big_Buck_Bunny_4K.webm",
        "https://vimeo.com/76979871",
        "vimeo.com/76979871",
        "Видео: rutube.ru/video/1234567890/, смотри",
        "https://twitch.tv",
        "twitch.tv/blender",
        "www.example.com",
        "http://192.168.0.1/watch?v=SkVqJ1SGeL0",
        "https://пример.рф/видео",
        "пример.рф",
    ])
    func recognizesOtherSites(link: String) {
        #expect(throws: Problem.otherSite) { try LinkReader.videoLink(in: link) }
    }

    @Test("Адреса, похожие на YouTube", arguments: ["https://", "http://", ""], [
        "youtube.com.example.com",
        "youtube.com.example.com/watch?v=SkVqJ1SGeL0",
        "youtu.be.example.com/SkVqJ1SGeL0",
        "notyoutube.com",
        "notyoutube.com/watch?v=SkVqJ1SGeL0",
        "not-youtube.com/watch?v=SkVqJ1SGeL0",
        "not_youtube.com/watch?v=SkVqJ1SGeL0",
        "notyoutu.be/SkVqJ1SGeL0",
        "youtube.org/watch?v=SkVqJ1SGeL0",
        "youtubе.com/watch?v=SkVqJ1SGeL0",  // «е» здесь русская
        "example.com/youtube.com/watch?v=SkVqJ1SGeL0",
        "example.com/https://www.youtube.com/watch?v=SkVqJ1SGeL0",
        "example.com/?url=https://www.youtube.com/watch?v=SkVqJ1SGeL0",
        "example.com?youtube.com/watch?v=SkVqJ1SGeL0",
        "example.com#youtube.com/watch?v=SkVqJ1SGeL0",
        "youtube.com@example.com",
        "youtube.com@example.com/watch?v=SkVqJ1SGeL0",
        "www.youtube.com:443@example.com/watch?v=SkVqJ1SGeL0",
    ])
    func isNotFooledByLookalikes(scheme: String, address: String) {
        #expect(throws: Problem.otherSite) { try LinkReader.videoLink(in: scheme + address) }
    }

    @Test("Ссылки нет", arguments: [
        "",
        " \n\t ",
        "application",
        "SkVqJ1SGeL0",
        "-kxepo4v5ng",
        "Код видео SkVqJ1SGeL0",
        "watch?v=SkVqJ1SGeL0",
        "YouTube",
        "Как скачать видео? Подскажите, пожалуйста...",
        "Первое предложение.Второе предложение, т.е. без пробела, и т.д.",
        "Цена 1.5 тыс.руб./мес., с 12.05.2026 и/или по договорённости",
        "Отпуск 2026 (1080p).mp4",
        "отчёт.pdf",
        "/Users/ivan/Movies/Отпуск.mov",
        "file:///Users/ivan/Movies/Отпуск.mov",
        "https://",
        "http://.",
        "?!.,:;/#@&",
        "😀",
    ])
    func findsNothingInOrdinaryText(text: String) {
        #expect(throws: Problem.noLink) { try LinkReader.videoLink(in: text) }
    }

    @Test("Если видео нет, приложение объясняет первую ссылку на YouTube, а не на другой сайт", arguments: [
        ("https://vimeo.com/76979871 https://www.youtube.com/playlist?list=PL6B3937A5D230E335", Problem.playlist),
        ("https://www.youtube.com/@BlenderStudio https://vimeo.com/76979871", .notVideo),
        ("https://youtu.be/SkVq https://www.youtube.com/playlist?list=PL6B3937A5D230E335", .unavailable),
        ("Привет. Вот: https://vimeo.com/76979871", .otherSite),
    ])
    func explainsTheMostRelevantLink(text: String, problem: Problem) {
        #expect(throws: problem) { try LinkReader.videoLink(in: text) }
    }

    @Test("Мегабайт случайно вставленного текста не подвешивает окно", arguments: [
        "Обычный текст, в котором нет ссылок. ", "слитно", "😀", ".", "/", "@", "a.b ", "a.b/",
        "https://", "https://example.com/?a=b ", "youtu.be/ ", "https://www.youtube.com/watch?v=",
    ])
    func readsHugeTextQuickly(piece: String) throws {
        let text = String(repeating: piece, count: 1_000_000 / piece.utf8.count) + " https://youtu.be/SkVqJ1SGeL0"

        // Время процессора, а не по часам: соседние тесты и сборки на него почти не влияют.
        let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let link = try LinkReader.videoLink(in: text)
        let seconds = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1_000_000_000

        #expect(link.videoID == "SkVqJ1SGeL0")
        // Предел с большим запасом: в тестах код работает в несколько раз медленнее, чем в готовом приложении.
        // Если время начнёт расти быстрее длины текста, разбор займёт минуты.
        #expect(seconds < 5, "Разбор занял \(seconds) с")
    }
}
