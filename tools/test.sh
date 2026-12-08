#!/usr/bin/env bash
# Run the headless test-suite:  tools/test.sh [filter]
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . -s tests/run_tests.gd "$@" 2>&1 | grep -v "^Picked\|ALSA\|^WARNING: All audio\|at: initialize\|^$" 
exit ${PIPESTATUS[0]}
