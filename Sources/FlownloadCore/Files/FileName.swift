import Foundation

/// Имя файла из названия видео и качества.
public enum FileName {
    /// Диски Mac и флешки вмещают в имя 255 единиц UTF-16, а сетевые диски с Linux — 255 байт.
    /// Байтов в тексте не меньше, чем таких единиц, поэтому 255 байт подходят везде.
    private static let limit = 255
    /// Последний номер, который получает файл с занятым именем. Место для него оставлено в каждом имени.
    static let lastNumber = 999

    /// Например, «Название (1080p).mp4», а без качества «Название.m4a».
    /// Если после очистки от названия ничего не осталось, вместо него берётся `videoID`.
    public static func make(title: String, videoID: String, quality: String?, fileExtension: String) -> String {
        let ending = (quality.map { " (\($0))" } ?? "") + "." + fileExtension
        var name = shortened(clean(title), to: limit - " \(lastNumber)\(ending)".utf8.count)
        // Без качества точка в конце названия слилась бы с точкой перед расширением.
        if quality == nil { name = name.replacing(#/[ .]+$/#, with: "") }
        return (name.isEmpty ? videoID : name) + ending
    }

    /// Например, «Название (1080p) 2.mp4».
    static func numbered(_ name: String, _ number: Int) -> String {
        let dot = name.lastIndex(of: ".") ?? name.endIndex
        return name[..<dot] + " \(number)" + name[dot...]
    }

    /// Убирает из названия всё, что мешает имени файла. Знаки `\ : | ? * " < >` запрещены на флешках:
    /// macOS подменяет их так, что на Windows и телевизоре вместо них видны квадратики.
    private static func clean(_ title: String) -> String {
        var text = ""
        for character in title {
            let scalars = character.unicodeScalars
            // U+2800 — пустой знак шрифта Брайля, на YouTube им подменяют пробел.
            if character.isWhitespace || character == "\u{2800}" {
                if text.last != " " { text += " " }
            } else if scalars.contains(where: "/\\:|".unicodeScalars.contains) {
                // Пока отмечаем место переводом строки: он ни с чем не сливается, а настоящих уже не осталось.
                text += "\n"
            } else if scalars.contains("\"") {
                text += "'"
            } else if !scalars.contains(where: { "?*<>".unicodeScalars.contains($0) || isUnknown($0) }), !scalars.allSatisfy(isInvisible) {
                // В эмодзи, арабском и хинди от невидимых знаков зависит вид текста, а в латинице и кириллице они лишние.
                let needsInvisible = scalars.first!.value >= 0x590
                text.unicodeScalars += scalars.filter { needsInvisible || !isInvisible($0) || $0.properties.isVariationSelector }
            }
        }
        // Точка в начале сделала бы файл скрытым.
        return text.replacing(#/^[ .\n]+|[ \n]+$/#, with: "")
            .replacing(#/ *\n[ \n]*/#) { $0.output.contains(" ") ? " - " : "-" }
    }

    /// Оставляет столько целых знаков, сколько помещается.
    private static func shortened(_ text: String, to room: Int) -> String {
        var room = room
        let kept = text.prefix {
            room -= length($0)
            return room >= 0
        }
        return kept.endIndex == text.endIndex ? text : String(kept.replacing(#/[ -]+$/#, with: ""))
    }

    /// Сколько места занимает знак. Диски HFS+ хранят буквы со значками по частям, поэтому учитываем и такую запись.
    private static func length(_ character: Character) -> Int {
        let text = String(character)
        return max(text.utf8.count, text.decomposedStringWithCanonicalMapping.utf16.count)
    }

    private static func isInvisible(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isDefaultIgnorableCodePoint || scalar.properties.generalCategory == .control
    }

    /// Знаков, которых нет в Unicode этой версии macOS, диск не принимает.
    private static func isUnknown(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.generalCategory == .unassigned
    }
}
