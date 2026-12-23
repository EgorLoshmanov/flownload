/// Что приложение говорит человеку, когда что-то пошло не так.
public struct ProblemMessage: Equatable, Sendable {
    /// Что случилось, одной короткой фразой.
    public let title: Phrase
    /// Что теперь делать.
    public let advice: Phrase

    public init(title: Phrase, advice: Phrase) {
        self.title = title
        self.advice = advice
    }
}
