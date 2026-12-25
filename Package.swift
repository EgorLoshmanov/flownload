// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Flownload",
    platforms: [.macOS(.v14)],
    targets: [
        // Вся логика без окон: ссылки, качества, скачивание, преобразование, обновления.
        .target(name: "FlownloadCore"),
        // Окно приложения и его состояния.
        .target(
            name: "FlownloadUI",
            dependencies: ["FlownloadCore"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // Запуск приложения.
        .executableTarget(
            name: "Flownload",
            dependencies: ["FlownloadCore", "FlownloadUI"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // Снимки всех экранов для проверки внешнего вида. В приложение не входит.
        .executableTarget(
            name: "FlownloadSnapshots",
            dependencies: ["FlownloadCore", "FlownloadUI"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // Общие помощники тестов: пути проекта, временные папки, подставные программы.
        .target(name: "TestSupport", path: "Tests/TestSupport"),
        // Здесь же проверяется приложение целиком, поэтому нужно и окно.
        .testTarget(name: "FlownloadCoreTests", dependencies: ["FlownloadCore", "FlownloadUI", "TestSupport"]),
        .testTarget(name: "FlownloadUITests", dependencies: ["FlownloadCore", "FlownloadUI", "TestSupport"]),
    ]
)
