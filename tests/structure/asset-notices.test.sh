#!/usr/bin/env bash
. "$(dirname "${BASH_SOURCE[0]}")/../helpers.sh"
new_tempdir area

# The index includes newly staged artwork. NUL separators preserve unusual paths.
assets="$area/tracked"
git -C "$ROOT" ls-files -z > "$assets" || exit 1
check_assets() {
  python3 - "$ROOT" "$1" <<'PY'
import os
from pathlib import Path
import re
import sys

root, inventory = map(Path, sys.argv[1:])
images = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg", ".ico"}
fonts = {".ttf", ".otf", ".woff", ".woff2"}
notices = (root / "THIRD_PARTY_NOTICES.md").read_text()

def first_party(path):
    if path.startswith(("brand/", "tests/fixtures/", "skills/listing-kit/templates/",
                        "examples/expo-recipe-box/assets/")):
        return True
    if path == "tests/contract/ipad-2048x2732.png":
        return True
    parts = path.split("/", 2)
    return (len(parts) == 3 and parts[0] == "examples"
            and parts[2].startswith((".listing-kit/raw/", "fastlane/screenshots/",
                                     "fastlane/metadata/", "store-assets/")))

missing = []
for name in inventory.read_bytes().split(b"\0"):
    path = os.fsdecode(name)
    ext = Path(path).suffix.lower()
    if ext not in images | fonts or (ext in images and first_party(path)):
        continue
    # Accept a full path in prose, inline code or a Markdown link.
    if not re.search(r"(?<![\w./-])" + re.escape(path) + r"(?![\w/-]|\.\w)", notices):
        missing.append(path)
if missing:
    sys.exit("Missing asset notice: " + ", ".join(missing))
PY
}

it "each tracked image and font has a known source"
if out="$(check_assets "$assets" 2>&1)"; then pass; else fail "$out"; fi

it "an uncredited font in the inventory fails the check"
cp "$assets" "$area/extra-font"
printf 'skills/listing-kit/assets/fonts/Uncredited.ttf\0' >> "$area/extra-font"
out="$(check_assets "$area/extra-font" 2>&1)"
assert_eq 1 "$?"
assert_contains "$out" 'Missing asset notice: skills/listing-kit/assets/fonts/Uncredited.ttf'

it "the Recipe Box assets contain none of the original Expo template PNGs"
if out="$(python3 - "$ROOT/examples/expo-recipe-box/assets" <<'PY'
import hashlib
from pathlib import Path
import sys

# SHA-256 of the six original files on main, before the artwork replacement.
original = {
    "fb139c2dee362ebf2070e23b96da6fc0d43f8492de38b8af1fd7223e19b5861d",  # android-icon-background.png
    "9e3d0315a33c6799de601dd34cd8bf8cc3a8d16f3bf75592baec2ceb7240b391",  # android-icon-foreground.png
    "6371fc2c12e33ad2215a86c281db3d682a81bebe7c957a842c13b8bf00cceb83",  # android-icon-monochrome.png
    "a4e030697a7571b3e95d31860e4da55d2f98e5e861e2b55e414f45a8556828ba",  # favicon.png
    "119462bb78eb240a65c869fc067ee599639b3cb5a41953f25c07b17d2a8c7e0f",  # icon.png
    "5f4c0a732b6325bf4071d9124d2ae67e037cb24fcc9c482ef82bea742109a3b8",  # splash-icon.png
}
for path in Path(sys.argv[1]).glob("*.png"):
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest in original:
        sys.exit("Expo template artwork: " + path.name)
PY
)"; then pass; else fail "$out"; fi
summary
