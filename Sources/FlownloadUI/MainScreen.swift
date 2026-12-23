import FlownloadCore
import SwiftUI

/// Единственное окно приложения.
public struct MainScreen: View {
    @Environment(\.appLanguage) private var language

    public init() {}

    public var body: some View {
        Text(ScreenTexts.invitation.text(in: language))
            .frame(width: 520, height: 360)
    }
}
