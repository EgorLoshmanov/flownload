import AppKit
import ObjectiveC

/// То, что у настоящего приложения есть само, а инструменту без Info.plist нужно подготовить.
enum SystemSetup {
    /// Сообщает macOS, на каких языках говорит приложение. Без этого системные надписи, например на кнопке вставки, остались бы английскими.
    static func declareLanguages() {
        guard let info = CFBundleGetInfoDictionary(CFBundleGetMainBundle()) as NSDictionary? as? NSMutableDictionary else { return }
        info["CFBundleLocalizations"] = ["en", "ru"]
        info["CFBundleDevelopmentRegion"] = "en"
        info["CFBundleAllowMixedLocalizations"] = true
    }

    /// Даёт снимкам свой буфер обмена со ссылкой. Кнопка вставки выглядит рабочей, а буфер человека никто не читает и не меняет.
    static func useOwnPasteboard() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("Flownload snapshots"))
        pasteboard.clearContents()
        pasteboard.setString("https://youtu.be/demo-common", forType: .string)
        guard let getter = class_getClassMethod(NSPasteboard.self, #selector(getter: NSPasteboard.general)) else { return }
        let own: @convention(block) (AnyObject) -> NSPasteboard = { _ in pasteboard }
        method_setImplementation(getter, imp_implementationWithBlock(own))
    }
}
