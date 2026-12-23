import FlownloadCore
import FlownloadUI
import Foundation
import Testing

/// Что происходит при запуске: напоминание о правах (10.1) и новая версия (9.1, 9.2).
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LaunchTests {
    let screen = TestScreen()
    let release = AppRelease(version: "1.1.0", page: URL(string: "https://github.com/example/flownload/releases")!)
    var model: ScreenModel { screen.model }

    // MARK: Напоминание о правах, признак 10.1

    @Test("Напоминание о правах появляется при первом запуске и больше не показывается (10.1)")
    func rightsReminderIsShownOnce() {
        screen.reminderShown = false
        screen.relaunch()
        model.start()
        #expect(model.showsRightsReminder)
        model.hideRightsReminder()
        #expect(!model.showsRightsReminder)

        screen.relaunch()
        model.start()
        #expect(!model.showsRightsReminder)
    }

    @Test("Напоминание не повторяется, даже если приложение закрыли, не нажав «Понятно»")
    func rightsReminderIsNotRepeated() {
        screen.reminderShown = false
        screen.relaunch()
        model.start()
        #expect(model.showsRightsReminder)

        screen.relaunch()
        model.start()
        #expect(!model.showsRightsReminder)
    }

    @Test("Напоминание видно до первой ссылки: сначала его закрывают, потом вставляют")
    func linkWaitsUntilTheReminderIsClosed() {
        screen.reminderShown = false
        screen.relaunch()
        model.start()
        #expect(!model.acceptsLink)
        model.paste("video:first")
        #expect(model.stage == .start)

        model.confirm()
        #expect(!model.showsRightsReminder, "Enter нажимает «Понятно»")
        #expect(model.acceptsLink)
        model.paste("video:first")
        #expect(model.stage == .lookingUp(VideoLink(videoID: "first")))
    }

    // MARK: Новая версия, признаки 9.1 и 9.2

    @Test("О новой версии приложение сообщает, не мешая работать (9.1)")
    func newReleaseDoesNotInterrupt() async throws {
        try await screen.show(.test())
        screen.release = release
        model.start()
        try await screen.wait { model.newRelease == release }
        #expect(model.stage == .choosing(.test()))
        #expect(model.acceptsLink)

        model.openReleasePage()
        #expect(screen.pagesOpened == [release.page])

        model.hideRelease()
        #expect(model.newRelease == nil)
        #expect(model.stage == .choosing(.test()))
    }

    @Test("Если новой версии нет, ничего не появляется (9.2)")
    func nothingIsShownWithoutARelease() async throws {
        model.start()
        try await screen.wait { screen.releaseChecks == 1 }
        try await screen.settle()
        #expect(model.newRelease == nil)
        model.openReleasePage()
        #expect(screen.pagesOpened.isEmpty)
    }

    @Test("Повторное появление окна не проверяет версию ещё раз")
    func startsOnlyOnce() async throws {
        model.start()
        model.start()
        try await screen.wait { screen.releaseChecks > 0 }
        try await screen.settle()
        #expect(screen.releaseChecks == 1)
    }
}
