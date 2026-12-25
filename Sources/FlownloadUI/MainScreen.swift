import FlownloadCore
import SwiftUI

/// Единственное окно приложения. Что показывать, решает `ScreenModel`.
public struct MainScreen: View {
    @Environment(\.appLanguage) private var language
    @FocusState private var focus: FocusTarget?
    @State private var maxHeight: CGFloat?
    /// Содержимое выше экрана, поэтому карточка прокручивается.
    @State private var isTooHigh = false
    private let model: ScreenModel

    public init(model: ScreenModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            if model.showsRightsReminder {
                RightsReminder(model: model)
            } else {
                Form {
                    Section { LinkRow(model: model, focus: $focus) }
                    if let video = model.video {
                        Section { VideoCard(model: model, video: video, focus: $focus) }
                    }
                    if case .choosing = model.stage {
                        Section { FolderRow(model: model) }
                    }
                }
                .formStyle(.grouped)
                // Иначе полоса мелькает, когда окно растёт, а если macOS показывает полосы всегда, остаётся насовсем.
                .scrollIndicators(isTooHigh ? .automatic : .never)
                // Прокрученная карточка не должна заезжать под заголовок окна.
                .clipped()
                message
                MainButtons(model: model)
                    .padding(.top, isTooHigh ? 20 : 0)
                    .overlay(alignment: .top) { if isTooHigh { Divider() } }
                if let release = model.newRelease {
                    ReleaseBar(model: model, release: release)
                }
            }
        }
        .frame(maxHeight: maxHeight)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 560)
        .onGeometryChange(for: Bool.self) { [maxHeight] in $0.size.height >= maxHeight ?? .infinity } action: { isTooHigh = $0 }
        .modifier(ScreenChange(screen: screen))
        .background { ScreenFitter(maxHeight: $maxHeight) }
        .plainTitleBar()
        .onAppear(perform: model.start)
        .onChange(of: focusForStage, initial: true) { focus = focusForStage }
        .onChange(of: announcement) { announce() }
    }

    /// Сообщение посреди окна, пока карточки видео нет.
    @ViewBuilder private var message: some View {
        switch model.stage {
        case .start: Invitation()
        case .lookingUp: LookupProgress(model: model)
        case .failed(let failure) where model.video == nil: FailureMessage(model: model, failure: failure)
        case .choosing, .downloading, .finished, .failed: EmptyView()
        }
    }

    /// Что сейчас на экране, без подробностей вроде процентов.
    private enum Screen {
        case reminder, start, lookingUp, choosing, downloading, finished, failed
    }

    private var screen: Screen {
        if model.showsRightsReminder { return .reminder }
        return switch model.stage {
        case .start: .start
        case .lookingUp: .lookingUp
        case .choosing: .choosing
        case .downloading: .downloading
        case .finished: .finished
        case .failed: .failed
        }
    }

    /// Куда попадают нажатия клавиш, когда меняется экран.
    private var focusForStage: FocusTarget? {
        if model.showsRightsReminder { return nil }
        return switch model.stage {
        case .start: .link
        case .choosing: .qualities
        // Неподходящую ссылку удобно сразу исправить.
        case .failed(let failure) where failure.step == .readingLink: .link
        case .lookingUp, .downloading, .finished, .failed: nil
        }
    }

    /// Что VoiceOver говорит сам, потому что на экране это появилось без участия человека.
    private var announcement: String? {
        switch model.stage {
        case .finished: ScreenTexts.finished.text(in: language)
        case .failed(let failure): "\(failure.message.title.text(in: language)). \(failure.message.advice.text(in: language))"
        case .start, .lookingUp, .choosing, .downloading: nil
        }
    }

    private func announce() {
        if let announcement { AccessibilityNotification.Announcement(announcement).post() }
    }
}

/// Части окна, которые принимают нажатия клавиш.
enum FocusTarget: Hashable {
    case link
    case qualities
}

private extension View {
    /// Заголовок окна сливается с содержимым, как в Системных настройках.
    @ViewBuilder func plainTitleBar() -> some View {
        if #available(macOS 15, *) {
            toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            toolbarBackground(.hidden, for: .windowToolbar)
        }
    }
}

extension Text {
    init(_ phrase: Phrase, in language: AppLanguage) {
        self.init(phrase.text(in: language))
    }
}
