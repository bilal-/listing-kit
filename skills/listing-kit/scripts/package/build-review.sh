#!/usr/bin/env bash
# Build listing-review.html — a single, static, read-only review page for the
# fastlane listing at the app root: store copy (copy buttons + char counts),
# screenshots grouped by device class, generated graphics, and the validator's
# output embedded verbatim. Open the file in any browser; no server needed.
#
# Usage: build-review.sh [<app-root>]    (default: current directory)
# Exit:  0 = wrote listing-review.html, 1 = generation failed, 2 = usage / scan error, 3 = credential found.
# Read-only: never writes into fastlane/.
set -uo pipefail

ROOT=; prepared=0; coverage_view=; options=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help) echo "Usage: listing-kit review [app-root] [--verbose] [--as-of YYYY-MM-DD] [--ios-sdk X.Y]"; exit 0 ;;
    --prepared) prepared=1 ;;
    --coverage-view) [ "$#" -ge 2 ] || exit 2; coverage_view="$2"; options+=("$1" "$2"); shift ;;
    --verbose) options+=("$1") ;;
    --as-of|--ios-sdk)
      [ "$#" -ge 2 ] && [ -n "$2" ] || { echo "$1 needs a value" >&2; exit 2; }
      options+=("$1" "$2"); shift ;;
    -*) echo "Unknown option: $1" >&2; exit 2 ;;
    *) [ -z "$ROOT" ] || { echo "Expected one app root" >&2; exit 2; }; ROOT="$1" ;;
  esac
  shift
done
ROOT="${ROOT:-.}"
[ -d "$ROOT" ] || { echo "Not a directory: $ROOT" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "Need python3 to build the review page." >&2; exit 2; }

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "$prepared" = 0 ]; then
  exec python3 -I -B "$SELF_DIR/../lib/review_inputs.py" "$SELF_DIR/${BASH_SOURCE[0]##*/}" "$ROOT" ${options[@]+"${options[@]}"}
fi
VALIDATOR="$SELF_DIR/../validate/validate-listing.sh"

# Keep the transcript visible even if the validator exits without a matching verdict.
VAL_RAW="$(mktemp)"; VAL_TXT="$(mktemp)"
trap 'rm -f "$VAL_RAW" "$VAL_TXT"' EXIT
if [ ! -f "$VALIDATOR" ]; then
  echo "Error: failed to capture validation transcript (missing $VALIDATOR)." >&2
  exit 1
fi
val_rc=0
# The page is often committed, so it names the app relative to its git
# repository (or by folder name), never by its absolute local path.
app_abs="$(cd "$ROOT" && pwd)"
page_root="${LK_REVIEW_DISPLAY_ROOT:-$app_abs}"
real_app=
case "$page_root" in
  /*)
    real_app="$page_root"
    if prefix="$(git -C "$page_root" rev-parse --show-prefix 2>/dev/null)"; then
      prefix="${prefix%/}"; page_root="${prefix:-.}"
    else
      page_root="$(basename "$page_root")"
    fi ;;
esac
LK_REVIEW_DISPLAY_ROOT="$page_root" bash "$VALIDATOR" "$ROOT" --prepared --review ${options[@]+"${options[@]}"} >"$VAL_RAW" 2>&1 || val_rc=$?
# Backstop: diagnostics that resolve paths themselves can still print the real
# location, so rewrite every spelling of the app's absolute path.
if ! python3 -I - "$VAL_RAW" "$page_root" "$real_app" "$app_abs" "$PWD" <<'PY'
import os, re, sys
path, label, *roots = sys.argv[1:]
spellings = set()
for root in filter(None, roots):
    spellings.update({root.rstrip("/"), os.path.realpath(root)})
spellings -= {"", "/"}
with open(path, encoding="utf-8", errors="surrogateescape") as f:
    text = f.read()
for spelling in sorted(spellings, key=len, reverse=True):
    text = re.sub(re.escape(spelling) + r"(?![^/\s\"'),;:\]])", lambda _: label, text)
with open(path, "w", encoding="utf-8", errors="surrogateescape") as f:
    f.write(text)
PY
then
  echo "Error: failed to capture validation transcript." >&2
  exit 1
fi
case "$val_rc" in
  3|4) cat "$VAL_RAW" >&2; [ "$val_rc" = 3 ] && exit 3; exit 2 ;;
esac
if ! LC_ALL=C sed $'s/\x1b\\[[0-9;]*m//g' "$VAL_RAW" > "$VAL_TXT"; then
  echo "Error: failed to capture validation transcript." >&2
  exit 1
fi
verdict="$(awk 'NF {last=$0} END {print last}' "$VAL_TXT")"
crash=""
case "$val_rc/$verdict" in
  "0/LISTING VALID"|"1/LISTING HAS FAILURES") ;;
  *) crash="validator crashed (exit $val_rc): missing or inconsistent final verdict"
     echo "$crash" >&2
     # A crash may precede the validator's scan. Scan before rendering its report.
     scan_rc=0
     bash "$SELF_DIR/../lib/secret-scan.sh" --prepared-listing "$ROOT" >/dev/null || scan_rc=$?
     case "$scan_rc" in 0) ;; 1) exit 3 ;; *) exit 2 ;; esac ;;
esac

OUT="$ROOT/listing-review.html"
python3 -I -B "$SELF_DIR/review_page.py" "$ROOT" "$VAL_TXT" "$OUT" "$SELF_DIR/../lib" "$crash" "$coverage_view" || { rc=$?; echo "Error: review page generation failed." >&2; exit "$rc"; }
[ -z "$crash" ]
