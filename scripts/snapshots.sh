#!/bin/bash
# Снимает все экраны приложения на двух языках и в двух темах: build/snapshots/
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh

swift build --product FlownloadSnapshots ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"}
"$(swift build --product FlownloadSnapshots ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"} --show-bin-path)/FlownloadSnapshots" build/snapshots "$@"
