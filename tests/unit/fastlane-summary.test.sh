#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/../helpers.sh"
it "publish preview, receipt, and display classification regressions"
python3 -IB "$ROOT/tests/unit/fastlane_summary.py"
assert_eq 0 "$?"
summary
