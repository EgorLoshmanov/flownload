#!/bin/bash
# Запускает все тесты проекта.
# Только часть тестов: scripts/test.sh --filter ExternalProgram
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh

exec swift test ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"} ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"} "$@"
