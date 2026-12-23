import FlownloadCore
import SwiftUI

/// Карточка видео: обложка с названием, а под ней то, что сейчас происходит.
struct VideoCard: View {
    let model: ScreenModel
    let video: VideoDetails
    let focus: FocusState<FocusTarget?>.Binding

    var body: some View {
        VideoHeader(video: video, request: request)
        switch model.stage {
        case .choosing: ChoiceRows(model: model, video: video, focus: focus)
        case .downloading(let request, let progress): ProgressRow(model: model, request: request, progress: progress)
        case .finished(_, let file): FinishedRow(file: file)
        case .failed(let failure): FailureRow(failure: failure)
        case .start, .lookingUp: EmptyView()
        }
    }

    /// Что выбрано, если выбор уже сделан.
    private var request: DownloadRequest? {
        switch model.stage {
        case .downloading(let request, _), .finished(let request, _): request
        case .failed(let failure): if case .downloading(let request) = failure.step { request } else { nil }
        case .start, .lookingUp, .choosing: nil
        }
    }
}

/// Обложка, название, а под ним длительность или уже сделанный выбор.
private struct VideoHeader: View {
    @Environment(\.appLanguage) private var language
    let video: VideoDetails
    let request: DownloadRequest?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Cover(url: video.thumbnail)
            VStack(alignment: .leading, spacing: 4) {
                Text(video.title)
                    .font(.headline)
                    .lineLimit(3)
                    .help(video.title)
                if let request {
                    Text(ScreenTexts.chosen(request, in: language))
                        .foregroundStyle(.secondary)
                } else if let seconds = video.seconds {
                    Text(Formats.duration(seconds))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Formats.spokenDuration(seconds, in: language))
                }
            }
        }
    }
}
