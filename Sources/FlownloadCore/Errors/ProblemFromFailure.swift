extension Problem {
    /// Узнаёт по словам yt-dlp, что случилось. Причину, которая связана с видео, он пересказывает словами YouTube.
    init(_ failure: YtDlpFailure) {
        self = Self.signs.first { failure.message.contains($0.words) }?.problem ?? .unexpected(details: failure.message)
    }

    /// Слова, по которым узнаётся каждый случай. Порядок важен: сначала идут более точные.
    private static var signs: [(words: Regex<Substring>, problem: Problem)] {
        [
            // YouTube не доверяет этому адресу в интернете или получил от него слишком много запросов.
            (/not a bot|captcha|rate-limited|HTTP Error 429/, .botCheck),
            (/confirm your age|inappropriate for some users/, .ageRestricted),
            (/channel's members|members-only/, .membersOnly),
            (/requires payment|Music Premium/, .paid),
            (/Private video|video is private/, .privateVideo),
            (/in your country/, .blockedInCountry),
            (/live event will begin|Premieres in|Premiere will begin/, .live),
            // «…on this app» означает другое: YouTube изменился, и yt-dlp пора обновить.
            (/Video unavailable|(?:video|recording) is (?:un|not |no longer )available(?! on this app)/, .unavailable),
            (/video has been removed|DRM protected/, .unavailable),
            // Так yt-dlp называет всё, что связано с сетью. Ответ сервера с ошибкой у него называется HTTPError.
            (/caused by (?:Transport|SSL|CertificateVerify|Proxy)Error|caused by IncompleteRead/, .noInternet),
            (/did not answer|CERTIFICATE_VERIFY_FAILED/, .noInternet),
            (/No space left on device|Disc quota exceeded/, .diskFull),
            // Например, на флешку с FAT32 не записать файл от 4 ГБ. Поможет другая папка.
            (/File too large/, .folderUnavailable),
        ]
    }
}

extension YtDlpAnswer {
    /// Убеждается, что это то самое видео и его можно скачать. Бывает, что нельзя, а yt-dlp не считает это ошибкой.
    func check(for link: VideoLink) throws(Problem) {
        if isUnfinishedBroadcast { throw .live }
        // SPEC.md, 7.2: такое видео не скачиваем, даже если YouTube его отдал.
        if ageLimit >= 18 { throw .ageRestricted }
        // Вместо платного фильма приходит его трейлер.
        if videoID != link.videoID { throw .paid }
    }
}
