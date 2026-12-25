#!/bin/bash
# Снимает все экраны приложения на двух языках и в двух темах: build/snapshots/
# С параметром --readme обновляет картинки для README.md: docs/images/
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh

swift build --product FlownloadSnapshots ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"}
TOOL="$(swift build --product FlownloadSnapshots ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"} --show-bin-path)/FlownloadSnapshots"

if [[ "${1:-}" == --readme ]]; then
    "$TOOL" docs/images 04-card -Shadow YES
    for picture in docs/images/04-card-*.png; do mv "$picture" "${picture/04-card/window}"; done
else
    "$TOOL" build/snapshots "$@"
fi
