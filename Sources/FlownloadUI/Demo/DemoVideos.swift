import FlownloadCore
import Foundation

/// Выдуманные видео для учебного режима и снимков.
///
/// Нужный случай открывается своей ссылкой: например, `https://youtu.be/demo-silent` — видео без звука.
/// Подходят и настоящие ссылки из docs/test-videos.md: для каждой показано похожее выдуманное видео или та же ошибка.
public nonisolated enum DemoVideo: CaseIterable {
    /// Обычное видео, лучшее качество 1080p.
    case ordinary
    /// Девять качеств с 60 кадрами, часть из них QuickTime не открывает.
    case detailed
    /// Вертикальное видео, Shorts.
    case vertical
    /// Видео без звука.
    case silent
    /// Очень длинное название, нет обложки, а размеры неизвестны.
    case bare
    /// Обычное видео, загрузка которого не удаётся.
    case failing

    /// Какое видео показать по ссылке. Незнакомая ссылка открывает обычное.
    static func video(for link: VideoLink) throws(Problem) -> DemoVideo {
        switch link.videoID {
        case "demo-detail", "4MmIogL_xGw", "jgCx9JTahSU", "6uZBuqQasQk", "Yz2Ji5_ELHU": .detailed
        case "demo-shorts", "-kxepo4v5ng", "7ZabnYTgkDU": .vertical
        case "demo-silent": .silent
        case "demo-nodata": .bare
        case "demo-failed": .failing
        case "demo-nowifi": throw .noInternet
        case "Crd8hmWsxqQ": throw .unavailable
        case "Hml7pTdWnf8": throw .privateVideo
        case "HtVdAasjOgU": throw .ageRestricted
        case "HzlZ2AYy7Fk": throw .membersOnly
        case "yYr8q0y5Jfg": throw .paid
        default: .ordinary
        }
    }

    public var link: VideoLink {
        let code = switch self {
        case .ordinary: "demo-common"
        case .detailed: "demo-detail"
        case .vertical: "demo-shorts"
        case .silent: "demo-silent"
        case .bare: "demo-nodata"
        case .failing: "demo-failed"
        }
        return VideoLink(videoID: code)
    }

    @MainActor public func details(in language: AppLanguage) -> VideoDetails {
        let all = [
            quality("144p", 5_200_000), quality("240p", 10_800_000), quality("360p", 22_900_000), quality("480p", 41_600_000),
            quality("720p", 88_400_000), quality("1080p", 176_500_000),
        ]
        let detailed = Array(all.prefix(4)) + [
            quality("720p60", 96_300_000), quality("1080p60", 189_700_000),
            quality("1440p60", 402_800_000, opensInQuickTime: false), quality("2160p60", 1_140_000_000, opensInQuickTime: false),
            quality("4320p60", 2_730_000_000, opensInQuickTime: false),
        ]
        let small = all.map { option in
            var option = option
            option.videoBytes = option.videoBytes.map { $0 / 20 }
            return option
        }
        let unknown = all.map { option in
            var option = option
            option.videoBytes = nil
            return option
        }

        return switch self {
        case .ordinary, .failing:
            details(DemoTexts.ordinary, 634, cover: .aurora, all, preselected: "1080p", audioBytes: 10_300_000, in: language)
        case .detailed:
            details(DemoTexts.detailed, 4_228, cover: .mountains, detailed, preselected: "1080p60", audioBytes: 68_400_000, in: language)
        case .vertical:
            details(DemoTexts.vertical, 16, cover: .sunset, small, preselected: "1080p", audioBytes: 260_000, in: language)
        case .silent:
            details(DemoTexts.silent, 48, cover: .mountains, small, preselected: "1080p", audioBytes: nil, in: language)
        case .bare:
            details(DemoTexts.bare, 7_325, cover: nil, unknown, preselected: "1080p", audioBytes: nil, in: language)
        }
    }

    @MainActor private func details(
        _ title: Phrase, _ seconds: Int, cover: DemoCover?, _ qualities: [QualityOption], preselected: String,
        audioBytes: Int64?, in language: AppLanguage
    ) -> VideoDetails {
        VideoDetails(
            link: link, title: title.text(in: language), seconds: seconds, thumbnail: cover?.file,
            qualities: qualities, preselected: preselected,
            audioFormatID: self == .silent ? nil : "140", audioBytes: audioBytes
        )
    }

    private func quality(_ label: String, _ bytes: Int64, opensInQuickTime: Bool = true) -> QualityOption {
        let lines = Int(label.prefix { $0 != "p" }) ?? 0
        return QualityOption(label: label, lines: lines, videoFormatID: label, videoBytes: bytes, opensInQuickTime: opensInQuickTime)
    }
}
