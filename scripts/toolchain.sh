# Подключается остальными скриптами: выбирает набор SDK и параметры сборки.
#
# В Command Line Tools без полного Xcode есть две особенности:
# - в SDK 27 не хватает части, нужной для окон SwiftUI, поэтому берём SDK 26;
# - сборщик не всегда сам находит часть, нужную для тестов, поэтому путь к ней указываем явно.

DEVELOPER_DIR_PATH="$(xcode-select -p)"
SWIFT_FLAGS=()
TEST_FLAGS=()

if [[ "$DEVELOPER_DIR_PATH" == */CommandLineTools ]]; then
    SDK="$(ls -d "$DEVELOPER_DIR_PATH"/SDKs/MacOSX26.*.sdk 2>/dev/null | sort -V | tail -1)"
    if [[ -z "$SDK" ]]; then
        echo "Не найден macOS SDK 26 в $DEVELOPER_DIR_PATH/SDKs. Установите полный Xcode или Command Line Tools с SDK 26." >&2
        exit 1
    fi
    SWIFT_FLAGS+=(--sdk "$SDK")
    # Сборщик не записывает в программу версию SDK, а по ней macOS решает, рисовать окна по-новому или по-старому.
    SDK_VERSION="$(plutil -extract Version raw "$SDK/SDKSettings.json")"
    SWIFT_FLAGS+=(-Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker "$SDK_VERSION")
    TEST_FLAGS+=(-Xswiftc -plugin-path -Xswiftc "$DEVELOPER_DIR_PATH/usr/lib/swift/host/plugins/testing")
fi
