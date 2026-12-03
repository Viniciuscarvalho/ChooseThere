#!/bin/bash
# Fast, low-memory unit-test loop. One simulator, no parallel clones, no UI tests.
# Usage: scripts/test-fast.sh                  -> all unit tests (~2.5 min)
#        scripts/test-fast.sh V2DrawTests ...   -> only those classes (~20 s after the first build)
set -euo pipefail
cd "$(dirname "$0")/.."

DEST="platform=iOS Simulator,name=iPhone 18 Pro,OS=27.0"
DD=".build-fast"   # private DerivedData, reused between runs

ONLY=()
if [ "$#" -eq 0 ]; then
  ONLY+=("-only-testing:ChooseThereTests")
else
  for c in "$@"; do ONLY+=("-only-testing:ChooseThereTests/$c"); done
fi

# Never run two xcodebuild at once on an 8 GB machine.
if pgrep -f "xcodebuild" >/dev/null; then
  echo "xcodebuild already running; wait for it to finish." >&2
  exit 1
fi

xcodebuild test \
  -project ChooseThere/ChooseThere.xcodeproj -scheme ChooseThere \
  -destination "$DEST" -derivedDataPath "$DD" \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -collect-test-diagnostics never -quiet \
  "${ONLY[@]}"
