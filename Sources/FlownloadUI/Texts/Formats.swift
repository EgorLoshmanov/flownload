import FlownloadCore
import Foundation

/// Числа записаны так, как принято в языке приложения, а не в настройках Mac: «48,2 МБ» и «48.2 MB».
enum Formats {
    /// Размер всегда примерный, поэтому лишних цифр нет: от 100 МБ — целые мегабайты, у гигабайтов — один знак после запятой.
    static func size(_ bytes: Int64, in language: AppLanguage) -> String {
        let step: Int64 = switch bytes {
        case ..<99_950_000: 1
        case ..<999_500_000: 1_000_000
        default: 100_000_000
        }
        let rounded = (bytes + step / 2) / step * step
        return rounded.formatted(.byteCount(style: .file, spellsOutZero: false).locale(language.locale))
    }

    /// Длительность, как в плеере: 2:30 или 1:10:28.
    static func duration(_ seconds: Int) -> String {
        Duration.seconds(max(seconds, 0)).formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond))
    }

    /// Длительность словами, для VoiceOver.
    static func spokenDuration(_ seconds: Int, in language: AppLanguage) -> String {
        time(seconds, units: [.hours, .minutes, .seconds], width: .wide, in: language)
    }

    /// Округляет вниз, чтобы 100 % было видно, только когда всё скачано.
    static func percent(_ fraction: Double, in language: AppLanguage) -> String {
        fraction.formatted(.percent.precision(.fractionLength(0)).rounded(rule: .down).locale(language.locale))
    }

    /// Округляет секунды до десятков, а время больше минуты — до минут, чтобы надпись не мелькала.
    static func timeLeft(_ seconds: Int, in language: AppLanguage) -> String {
        if seconds < 10 { return ScreenTexts.fewSecondsLeft.text(in: language) }
        let tens = (seconds + 9) / 10 * 10
        let time = tens < 60
            ? time(tens, units: [.seconds], width: .abbreviated, in: language)
            : time(max(seconds + 30, 60) / 60 * 60, units: [.hours, .minutes], width: .abbreviated, in: language)
        return ScreenTexts.timeLeft(time).text(in: language)
    }

    private static func time(
        _ seconds: Int, units: Set<Duration.UnitsFormatStyle.Unit>, width: Duration.UnitsFormatStyle.UnitWidth,
        in language: AppLanguage
    ) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: units, width: width).locale(language.locale))
    }
}

private extension AppLanguage {
    var locale: Locale { Locale(identifier: rawValue) }
}
