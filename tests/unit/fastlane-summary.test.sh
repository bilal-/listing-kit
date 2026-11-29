#!/usr/bin/env bash
set -eu
python3 -IB "$(dirname "$0")/fastlane_summary.py" "$@"
