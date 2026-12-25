import FlownloadCore

/// Названия выдуманных видео для учебного режима.
enum DemoTexts {
    static let ordinary = Phrase(
        ru: "Северное сияние над Кольским полуостровом: три ночи у костра",
        en: "Northern Lights over the Kola Peninsula: Three Nights by the Fire"
    )
    static let detailed = Phrase(ru: "Горы на рассвете. Полёт над перевалом в 8K", en: "Mountains at Dawn: Flying over the Pass in 8K")
    static let vertical = Phrase(ru: "Закат за 15 секунд 🌅 #shorts", en: "Sunset in 15 Seconds 🌅 #shorts")
    static let silent = Phrase(ru: "Туман над перевалом, съёмка без звука", en: "Fog over the Pass, Filmed without Sound")
    /// Ровно столько, сколько разрешает YouTube: 100 знаков.
    static let bare = Phrase(
        ru: "🎬🔥 САМОЕ ДЛИННОЕ НАЗВАНИЕ на канале: собираем походную кухню, варим кофе и чиним рюкзак 👨‍👩‍👧‍👦 ☕️🎒 #поход",
        en: "🎬🔥 THE LONGEST TITLE on this channel: building a camp kitchen, brewing coffee, mending a pack 👨‍👩‍👧‍👦 ☕️🎒"
    )
}
