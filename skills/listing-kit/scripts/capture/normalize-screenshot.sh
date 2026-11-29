#!/usr/bin/env bash
# Normalize a raw simulator/emulator capture into a store-compliant screenshot:
# 24-bit PNG (8-bit RGB, alpha flattened onto white). Raw `simctl`/`adb` output is
# 32-bit RGBA, which both stores reject.
#
# Usage:
#   normalize-screenshot.sh <in.png> <out.png>
#
# Exits 3 if ImageMagick is absent so the caller can tell the user to install it
# (brew install imagemagick / apt install imagemagick).
set -euo pipefail

in="${1:-}"; out="${2:-}"
if [ -z "$in" ] || [ -z "$out" ] || [ "$#" -ne 2 ]; then
  echo "Usage: $0 <in.png> <out.png>" >&2
  exit 2
fi
[ -f "$in" ] || { echo "Input not found: $in" >&2; exit 2; }

# Helpers live in ../lib; parameter expansion (not dirname) so this works on a bare PATH.
_here="${BASH_SOURCE[0]%/*}"; [ "$_here" = "${BASH_SOURCE[0]}" ] && _here=.
. "$_here/../lib/imagemagick.sh"
if ! im_resolve; then
  echo "ImageMagick not found; cannot flatten screenshots to RGB (both stores reject alpha)." >&2
  echo "Install it (brew install imagemagick / apt install imagemagick) and rerun." >&2
  exit 3
fi

mkdir -p "$(dirname "$out")"
im_channels off
"${IM[@]}" "$in" "${CHANNELS[@]}" -strip -depth 8 "PNG24:$out"
echo "Wrote screenshot: $out (PNG24)."
