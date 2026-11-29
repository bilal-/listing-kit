#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/../helpers.sh"

SUT="$SCRIPTS/capture/normalize-screenshot.sh"
IMGINFO="$SCRIPTS/lib/imginfo.py"

png() { fake_png "$1" "$2" "$3" 8 "${4:-6}"; }   # <path> <w> <h> [colortype=6]

new_tempdir TMP

it "exits 2 with no args"
OUT="$(bash "$SUT" 2>&1)"; RC=$?
assert_eq 2 "$RC"

it "exits 2 on an unknown mode"
png "$TMP/in.png" 1080 1920
OUT="$(bash "$SUT" "$TMP/in.png" "$TMP/out.png" --bogus 2>&1)"; RC=$?
assert_eq 2 "$RC"

it "exits 3 when ImageMagick is absent"
new_stubdir
OUT="$(PATH="$STUB_BIN" "$BASH_BIN" "$SUT" "$TMP/in.png" "$TMP/out.png" 2>&1)"; RC=$?
assert_eq 3 "$RC"
assert_contains "$OUT" "install"

it "flattens alpha to 8-bit RGB"
new_stubdir; stub magick
OUT="$(PATH="$STUB_BIN:$PATH" bash "$SUT" "$TMP/in.png" "$TMP/out.png" 2>&1)"; RC=$?
LOG="$(stub_log)"
assert_eq 0 "$RC"
assert_contains "$LOG" "-alpha remove -alpha off" "removes alpha"
assert_contains "$LOG" "-depth 8" "forces 8-bit depth"
assert_contains "$LOG" "-strip" "removes capture metadata"
assert_contains "$LOG" "PNG24:$TMP/out.png" "writes PNG24"
assert_not_contains "$LOG" "-crop" "preserves dimensions"

# End-to-end with real ImageMagick, when the machine has it.
. "$SCRIPTS/lib/imagemagick.sh"
if im_resolve convert; then
  it "real ImageMagick: RGBA 1080x2400 becomes RGB 1080x2400"
  "${IM[@]}" -size 1080x2400 xc:'rgba(255,0,0,0.5)' "PNG32:$TMP/rgba.png"
  bash "$SUT" "$TMP/rgba.png" "$TMP/real.png" >/dev/null 2>&1
  INFO="$(python3 "$IMGINFO" "$TMP/real.png" | cut -f1-4)"
  assert_eq "$(printf '1080\t2400\t8\t2')" "$INFO"
else
  it "real screenshot normalization"
  skip "no ImageMagick"
fi

summary
