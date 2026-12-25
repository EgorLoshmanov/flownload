#!/bin/bash
# Запускает все тесты проекта.
# Только часть тестов: scripts/test.sh --filter ExternalProgram
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh

# Многие тесты запускают программы. Если начать все сразу, компьютер захлёбывается, и тесты со сроками не успевают.
export SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=24

exec swift test ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"} ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"} "$@"
