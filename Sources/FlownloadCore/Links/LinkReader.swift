/// Находит в тексте ссылку на видео YouTube.
///
/// Системный поиск ссылок (`NSDataDetector`) не подходит: на мегабайте текста без пробелов он думает 4 секунды.
public enum LinkReader {
    /// Если подходящей ссылки нет, бросает `Problem`: `.noLink`, `.otherSite`, `.playlist`, `.notVideo` или `.unavailable`.
    public static func videoLink(in text: String) throws(Problem) -> VideoLink {
        var problem = Problem.noLink
        // В адресе всегда есть точка. Остальные слова пропускаем сразу, чтобы огромный текст не подвесил окно.
        for piece in text.unicodeScalars.split(whereSeparator: { !$0.canBeInLink }) where piece.contains(".") {
            guard let address = WebAddress(in: piece) else { continue }
            do {
                return try videoLink(at: address)
            } catch {
                // Ссылка на YouTube важнее ссылки на другой сайт, даже если стоит после неё.
                if problem == .noLink || problem == .otherSite { problem = error }
            }
        }
        throw problem
    }

    private static func videoLink(at address: WebAddress) throws(Problem) -> VideoLink {
        guard ["youtube.com", "youtube-nocookie.com", "youtu.be"].contains(address.domain) else { throw .otherSite }

        let (first, second) = (address.path.first, address.path.dropFirst().first)
        let code: Substring? = switch first {
        case "watch": address.parameter("v")
        // Плейлист или эфир канала, встроенный в чужую страницу. В этих словах тоже 11 знаков.
        case "embed" where second == "videoseries" || second == "live_stream": nil
        case "shorts", "live", "embed", "v": second
        default: address.domain == "youtu.be" ? first : nil
        }

        if (code ?? "").isEmpty, address.parameter("list") != nil { throw .playlist }
        guard let code else { throw .notVideo }
        let videoID = code.unicodeScalars.prefix(while: \.canBeInVideoID).prefix(11)
        guard videoID.count == 11 else { throw .unavailable }
        return VideoLink(videoID: String(videoID))
    }
}

/// Адрес страницы, найденный в тексте.
private struct WebAddress {
    /// Две последние части имени сайта строчными буквами: «youtube.com» и для «www.youtube.com», и для «m.youtube.com».
    let domain: String
    /// Части пути, например «shorts» и «-kxepo4v5ng».
    let path: [Substring]
    /// Параметры, например «v=SkVqJ1SGeL0» и «t=60s».
    private let parameters: [Substring]

    /// Ищет адрес в куске текста без пробелов и кавычек, например «Видео:https://youtu.be/SkVqJ1SGeL0?t=60».
    init?(in piece: Substring.UnicodeScalarView) {
        var rest = piece
        var followsScheme = false
        while !rest.isEmpty {
            // Перед косой чертой стоит имя сайта, «https:» или обычное слово.
            let head = rest.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
            let tail = rest[head.endIndex...]
            if head.last == ":", tail.starts(with: "//".unicodeScalars) {
                followsScheme = true
                rest = tail.dropFirst(2)
            } else if let domain = Self.domain(in: head),
                      followsScheme || Self.isFamiliar(domain, hasPath: tail.first == "/") {
                // Всё остальное — путь и параметры этого сайта, даже если внутри есть другая ссылка.
                let page = tail.prefix { $0 != "?" && $0 != "#" }
                self.domain = domain
                path = page.split(separator: "/").map(Substring.init)
                // Точка с запятой остаётся от «&amp;»: так «&» записан в коде страницы.
                parameters = tail[page.endIndex...].split { "?#&;".unicodeScalars.contains($0) }.map(Substring.init)
                return
            } else {
                followsScheme = false
                rest = tail.dropFirst()
            }
        }
        return nil
    }

    func parameter(_ name: String) -> Substring? {
        parameters.first { $0.hasPrefix(name + "=") }?.dropFirst(name.count + 1)
    }

    /// Достаёт имя сайта из начала адреса: «youtube.com» из «user@www.YouTube.com:443».
    private static func domain(in head: Substring.UnicodeScalarView) -> String? {
        let names = head.split { !$0.canBeInSiteName }
        guard let name = names.last(where: { $0.contains(".") }) else { return nil }
        // Дефис и подчёркивание в начале — знаки из текста: «-youtu.be/…», «_youtu.be/…_».
        let cleanName = String(name.drop { $0 == "-" || $0 == "_" }).lowercased()
        let parts = cleanName.split(separator: ".").suffix(2)
        return parts.count == 2 ? parts.joined(separator: ".") : nil
    }

    /// Похоже ли имя на сайт, если перед ним нет «https://». Без этой проверки сайтом показался бы и «отчёт.pdf».
    private static func isFamiliar(_ domain: String, hasPath: Bool) -> Bool {
        [".com", ".net", ".org", ".be", ".ru", ".рф"].contains(where: domain.hasSuffix)
            || hasPath && domain.unicodeScalars.suffix(2).allSatisfy { ("a"..."z").contains($0) }
    }
}

private extension Unicode.Scalar {
    var canBeInVideoID: Bool {
        switch self {
        case "a"..."z", "A"..."Z", "0"..."9", "-", "_": true
        default: false
        }
    }

    var canBeInSiteName: Bool {
        canBeInVideoID || self == "." || properties.isAlphabetic
    }

    /// Пробелы, кавычки, скобки, запятые и эмодзи отделяют ссылку от остального текста.
    var canBeInLink: Bool {
        canBeInSiteName || "/:?#&=;%+@".unicodeScalars.contains(self)
    }
}
