#!/usr/bin/env bash
source "$(dirname "$0")/../helpers.sh"
new_tempdir fixture
new_stubdir
export FL_TEST_VERSION="$(tail -n 1 "$SCRIPTS/fastlane/verified-versions.txt")"
export FL_FIXTURE="$fixture"
for tool in bash basename cat chmod cmp cp dirname find git grep head mkdir mktemp mv od python3 rm sleep sort tail touch tr uniq wc; do
  executable="$(type -P "$tool")" && [ "${executable#/}" != "$executable" ] &&
    ln -s "$executable" "$STUB_BIN/$tool" || exit 1
done
export PATH="$STUB_BIN"
export LK_TEST_FASTLANE="$STUB_BIN/fastlane"
unset APP_STORE_CONNECT_API_KEY_PATH SUPPLY_JSON_KEY LK_PUBLISH_UNVERIFIED LK_FASTLANE_TIMEOUT
export LK_SUPPORTS_IPHONE=0
app="$fixture/repo/mobile"
remote="$fixture/remote"
lk="$SKILL_DIR/bin/listing-kit"
mkdir -p "$app" "$remote/apple/screenshots" "$remote/apple/metadata/en-US"
git init -q "$fixture/repo"
printf '%s\n' '{"key":"SECRET-stub-apple-material","issuer_id":"12345678-1234-1234-1234-123456789012"}' > "$fixture/apple.json"
printf '%s\n' '{"type":"service_account","private_key":"SECRET-stub-play-material","client_email":"test@example.org"}' > "$fixture/play.json"
cat > "$STUB_BIN/fastlane" <<'PY'
#!/usr/bin/env python3
import hashlib, hmac, json, os, shutil, sys
from pathlib import Path
base = Path(os.environ["FL_FIXTURE"])
args = sys.argv[1:]
with open(os.environ["STUB_LOG"], "a") as log:
    # The approval token must never be an argument; it travels in the environment.
    assert os.environ.get("LK_APPLE_WRITE_TOKEN", "") not in args or not os.environ.get("LK_APPLE_WRITE_TOKEN")
    print(json.dumps(args), file=log)
failure = base / (args[0] + "-error") if args[0] in ("supply", "deliver") else None
if failure and failure.exists():
    assert os.environ["VERBOSE"] == "1"
    sys.stderr.buffer.write(failure.read_bytes())
    sys.exit(17)
if "FL_LOG_MODE" in os.environ:
    import signal, time
    tmp = Path(os.environ["TMPDIR"])
    logfile = tmp / f"spaceship123_{os.getpid()}_456.log"
    with (base / "log-runs").open("a") as record:
        print(json.dumps([str(tmp), tmp.stat().st_mode & 0o777, os.environ.get("VERBOSE"),
                          os.umask(0o077), list(p.name for p in tmp.glob("spaceship*.log"))]), file=record)
    # Emulate a logger ignoring VERBOSE to exercise the fallback on every exit path.
    logfile.write_text("private-response-marker")
    print("private-response-marker", flush=True)
    if args != ["--version"]:
        if os.environ["FL_LOG_MODE"] == "error":
            sys.exit(17)
        if os.environ["FL_LOG_MODE"] == "term":
            os.kill(os.getppid(), signal.SIGTERM)
            time.sleep(10)

def stall(marker):
    if (base / marker).exists():
        import subprocess
        subprocess.run([sys.executable, "-c",
            "import time,sys;from pathlib import Path;time.sleep(4);Path(sys.argv[1]).touch()",
            str(base / "orphan")], check=True)

def opt(key):
    return Path(args[args.index("--" + key) + 1])
apple_writer = Path(args[0]).name == "apple_text_upload.rb"
if apple_writer:
    if args[1] == "describe":
        assert len(args) == 4 and "LK_APPLE_WRITE_SECRET" not in os.environ
        if (base / "bad-description").exists():
            print("private-response-marker")
        version_id = "successor" if (base / "version-race").exists() and Path.cwd().name == "recheck" else "version-id"
        print("version 1.2.3", version_id, "PREPARE_FOR_SUBMISSION")
        info_id, version_loc, info_loc = "info-id", "version-localization", "info-localization"
        if (Path.cwd() / "metadata").exists():
            if (base / "info-race").exists():
                info_id = "replacement"
            if (base / "version-locale-race").exists():
                version_loc = "replacement"
            if (base / "info-locale-race").exists():
                info_loc = "replacement"
        print("appInfo", info_id, "DEVELOPER_REJECTED")
        print("locale en-US", version_loc, info_loc)
        sys.exit(0)
    script, mode, app_id, key_path, metadata, pins_path = args
    token = os.environ["LK_APPLE_WRITE_TOKEN"]
    assert len(token) == 64 and token not in args
    assert mode == "write" and Path(pins_path) == Path.cwd() / "apple-target.json"
    assert Path(pins_path).stat().st_mode & 0o077 == 0
    pins = json.loads(Path(pins_path).read_text())
    files = sorted([path.relative_to(Path.cwd()).as_posix(), hashlib.sha256(path.read_bytes()).hexdigest()]
                   for path in Path(metadata).rglob("*") if path.is_file())
    message = [app_id, pins["id"], pins["appInfoId"], pins["localizations"], files]
    secret = os.environ["LK_APPLE_WRITE_SECRET"]
    assert len(secret) == 64 and secret not in args
    expected = hmac.new(secret.encode("ascii"), json.dumps(message, separators=(",", ":")).encode(),
                        hashlib.sha256).hexdigest()
    assert hmac.compare_digest(token, expected)
    assert not (Path(metadata) / "review_information").exists()
    assert app_id == "example.apple" and key_path == str(base / "apple.json")
    args = ["apple_writer", "run", "--metadata_path", metadata]
if args == ["--version"]:
    if (base / "bad-version").exists():
        sys.exit(1)
    print(os.environ.get("FL_VERSION_OUTPUT", "fastlane " + os.environ["FL_TEST_VERSION"]))
elif args[1] in ("init", "download_metadata", "download_screenshots"):
    if (base / "deny").exists():
        print("forbidden", opt("api_key_path").read_text())
        sys.exit(1)
    store = "apple" if args[0] in ("deliver", "apple_writer") else "play"
    kind = "screenshots" if args[1] == "download_screenshots" else "metadata"
    if args[1] == "download_metadata" and Path.cwd().name in ("before", "recheck"):
        assert args[args.index("--app_version") + 1] == "1.2.3"
    stall("hang-download")
    dest = opt(kind + "_path")
    if store == "play":
        assert not dest.exists()
    assert base / "repo" not in dest.parents
    shutil.copytree(base / "remote" / store / kind, dest, dirs_exist_ok=True)
    if (base / "reencode").exists():
        for image in dest.rglob("*.png"):
            with image.open("ab") as stream:
                stream.write(b"store encoding")
    if "recheck" in dest.parts and (base / "versioned-plan").exists():
        shutil.copyfile(base / "saved", base / "repo/mobile/.listing-kit/listing.json")
    if "recheck" in dest.parts and (base / "tamper").exists():
        extra = dest.parent.parent / "upload/metadata/en-US/subtitle.txt"
        extra.write_text("outside approved set")
    if kind == "metadata" and (base / "race").exists():
        (base / "remote/apple/metadata/en-US/name.txt").write_text("Other editor")
else:
    store = "apple" if args[0] in ("deliver", "apple_writer") else "play"
    if (base / "hang-upload").exists() or (base / "interrupt-upload").exists():
        receipt = base / "repo/mobile/.listing-kit/publish.receipt.json"
        shutil.copyfile(receipt, base / "receipt-at-launch")
    if (base / "interrupt-before").exists():
        import signal, time
        os.kill(os.getppid(), signal.SIGINT)
        time.sleep(5)
    stall("hang-upload")
    if args[1] != "run":
        sys.exit(64)
    if (base / "auto-review").exists() and "--changes_not_sent_for_review" in args:
        assert args[args.index("--rescue_changes_not_sent_for_review") + 1] == "false"
        print((base / "auto-review").read_text())
        sys.exit(1)
    if apple_writer and (base / "missing-locale").exists():
        print("[!] private-response-marker", "missing locale fr-FR", "0 fields written", sep="\n")
        sys.exit(1)
    if (base / ("fail-" + store)).exists():
        sys.exit(1)
    if "--validate_only" in args:
        assert store == "play"
        assert "SUPPLY_VALIDATE_ONLY" not in os.environ
        (base / "validated").write_text(json.dumps(args))
        sys.exit(0)
    dest = base / "remote" / store
    for kind in ("metadata", "screenshots"):
        if "--" + kind + "_path" in args:
            for path in opt(kind + "_path").rglob("*"):
                if path.is_file():
                    rel = path.relative_to(opt(kind + "_path"))
                    with open(base / "sent", "a") as log:
                        print(store, rel, file=log)
                    (dest / kind / rel).parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(path, dest / kind / rel)
    if (base / "interrupt-upload").exists():
        import signal, subprocess, time
        subprocess.Popen([sys.executable, "-c",
                          "import sys,time;time.sleep(2);open(sys.argv[1], 'w').close()",
                          str(base / "interrupted-orphan")])
        os.kill(os.getppid(), signal.SIGINT)
        time.sleep(5)
PY
chmod +x "$STUB_BIN/fastlane"
cp "$STUB_BIN/fastlane" "$STUB_BIN/ruby" || exit 1
export STUB_LOG
cat > "$STUB_BIN/bundle" <<'SH2'
#!/usr/bin/env bash
echo "bundle $1 $2 $3 $BUNDLE_GEMFILE" >> "$STUB_LOG"
[ "$1" = exec ] && { [ "$2" = fastlane ] || [ "$2" = ruby ]; } || exit 2
shift 2
exec "$LK_TEST_FASTLANE" "$@"
SH2
chmod +x "$STUB_BIN/bundle" || exit 1
[ "$(command -v fastlane)" = "$LK_TEST_FASTLANE" ] && "$LK_TEST_FASTLANE" --version >/dev/null || exit 1
it "Git tracing is cleared before helpers invoke Git"
GIT_TRACE2_EVENT="$fixture/trace" GIT_TRACE_PACKET="$fixture/packet" "$BASH_BIN" -c '
  cd "$1" && source "$2" --suite-root "$TMPDIR" &&
    [ -z "${GIT_TRACE2_EVENT+x}${GIT_TRACE_PACKET+x}" ]
' _ "$fixture" "$HELPER_DIR/helpers.sh" && [ ! -e "$fixture/trace" ] && pass || fail "inherited Git tracing"

it "only the private stub and approved tools are reachable"
[ "$PATH" = "$STUB_BIN" ] && [ "$(command -v fastlane)" = "$STUB_BIN/fastlane" ] && pass || fail "unsafe fastlane PATH"
mkdir "$fixture/decoy"
printf '#!/bin/sh\nexit 19\n' > "$fixture/decoy/fastlane"
chmod +x "$fixture/decoy/fastlane"
PATH="$fixture/decoy:$PATH" BUNDLE_GEMFILE=fixture "$STUB_BIN/bundle" exec fastlane --version >/dev/null && pass || fail "bundle searched PATH for fastlane"
[ "$FAIL" -eq 0 ] || { summary; exit 1; }
run_lk() {
  rc=0
  out="$(cd "$app" && "$lk" "$@" 2>&1 </dev/null)" || rc=$?
  printf '%s\n' "$out" >> "$fixture/console"
}
a=(--store apple --app-identifier example.apple)
p=(--store play --package-name example.play)
setup_key=--apple-api-key-path
name='en-US/name.txt'
meta="$app/fastlane/metadata"
shots="$app/fastlane/screenshots"
ra="$remote/apple/metadata"
rs="$remote/apple/screenshots"
# Start with two display sets. The plan-coverage cases add a medium set later.
example="$fixture/example-fastlane"
cp -R "$ROOT/examples/expo-recipe-box/fastlane" "$example"
rm "$example/screenshots/en-US/"*_iphone-medium.png
cp -R "$example/metadata/." "$ra/"
rm -rf "$ra/android"
cp -R "$example/screenshots/." "$rs/"
it "Spaceship log ownership and child lifecycle"
python3 "$HELPER_DIR/unit/fastlane_logs.py" && pass || fail "Spaceship cleanup"

it "live pull regressions with stub fastlane"
python3 "$HELPER_DIR/unit/fastlane_live.py" "$lk" && pass || fail "live pull regressions"

it "setup refuses an in-repository credential (even above app root)"
cp "$fixture/apple.json" "$fixture/repo/k.json"
run_lk fastlane setup "${a[@]}" "$setup_key" "$fixture/repo/k.json"
assert_eq "$rc" 1
assert_contains "$out" "move"
rm "$fixture/repo/k.json"
it "setup checks selected app, pins Gemfile and stores only a private path"
echo 'gem "fastlane"' > "$app/Gemfile"
run_lk fastlane setup "${a[@]}" "$setup_key" "$fixture/apple.json"
assert_eq "$rc" 0
assert_contains "$out" "$FL_TEST_VERSION"
assert_not_contains "$out" "12345678-1234-1234-1234-123456789012"
assert_contains "$out" "apple.json"
assert_contains "$(cat "$STUB_LOG")" "bundle exec fastlane"
assert_contains "$(cat "$STUB_LOG")" "example.apple"
assert_eq "$(python3 -c 'import os,sys;print(oct(os.stat(sys.argv[1]).st_mode & 511))' "$app/.listing-kit/local.json" 2>/dev/null)" 0o600
assert_eq "$(cat "$app/.gitignore" 2>/dev/null)" ".listing-kit/local.json"
it "failure of the informational version probe permits a documented download"
touch "$fixture/bad-version"
run_lk fastlane setup "${a[@]}" "$setup_key" "$fixture/apple.json"
assert_eq "$rc" 0
assert_contains "$out" "Read-only access confirmed"
rm "$fixture/bad-version"

it "relative credential paths may resolve outside the repository"
run_lk fastlane setup "${a[@]}" "$setup_key" ../../apple.json
assert_eq "$rc" 0
it "setup keeps the working key when a new key is refused"
cp "$fixture/apple.json" "$fixture/rotated.json"
touch "$fixture/deny"
run_lk fastlane setup "${a[@]}" "$setup_key" "$fixture/rotated.json"
rm "$fixture/deny" "$fixture/rotated.json"
assert_ne "$rc" 0
assert_not_contains "$(cat "$app/.listing-kit/local.json")" "rotated.json"
it "pull bootstraps text and keeps downloaded images separate"
mkdir -p "$ra/review_information"
for stem in demo_user demo_password; do echo fixture-only > "$ra/review_information/$stem.txt"; done
mkdir "$fixture/repo/tmp"
TMPDIR="$fixture/repo/tmp" run_lk pull "${a[@]}"
assert_eq "$rc" 0
assert_file "$meta/$name"
assert_file "$app/.listing-kit/remote.lock.json"
[ -z "$(find "$app" \( -name demo_user.txt -o -name demo_password.txt \) -print)" ] && pass "pull excludes demo credentials" || fail "pull copied demo credentials"
assert_eq "$(find "$app/.listing-kit/remote/apple" -name '*.png' 2>/dev/null | wc -l | tr -d ' ')" 8
assert_ne "$(test -d "$shots" && echo yes)" yes
it "pull records raw bytes for a working field missing from the download"
mkdir -p "$meta/fr-CA"
echo "Local offer" > "$meta/fr-CA/promotional_text.txt"
run_lk pull "${a[@]}"
python3 - "$app/.listing-kit/remote.lock.json" "$meta/fr-CA/promotional_text.txt" <<'PYRAW'
import hashlib, json, sys
from pathlib import Path
raw = json.loads(Path(sys.argv[1]).read_text())["stores"]["apple"]["workingBytes"]
assert raw["metadata/fr-CA/promotional_text.txt"] == hashlib.sha256(Path(sys.argv[2]).read_bytes()).hexdigest()
PYRAW
[ "$?" -eq 0 ] && pass || fail "missing raw working hash"
rm -r "$meta/fr-CA"

it "raw working bytes protect a whitespace-only edit across pulls"
cp "$meta/$name" "$fixture/pulled-title"
printf '\n' >> "$meta/$name"
cp "$meta/$name" "$fixture/edited-title"
run_lk pull "${a[@]}"
echo "Changed remotely" > "$ra/$name"
run_lk pull "${a[@]}"
assert_eq "$rc" 1
cmp -s "$meta/$name" "$fixture/edited-title" && pass || fail "whitespace edit lost"
cp "$fixture/pulled-title" "$meta/$name"
cp "$fixture/pulled-title" "$ra/$name"

mkdir -p "$shots/en-US" "$meta/en-US" "$app/.listing-kit/flows"
echo keep > "$shots/en-US/01-hand.png"
echo flow > "$app/.listing-kit/flows/open.yaml"
cat > "$app/.listing-kit/listing.json" <<'JSON'
{"format":2,"app":{"ios":"example.apple","android":"example.play"},"platforms":{"supportsIpad":false},"locales":["en-US"],"targets":[{"id":"phone","store":"apple","state":"active","slot":"iphone-di-medium","size":[1206,2622]}],"screens":[{"id":"one","flow":".listing-kit/flows/open.yaml"}]}
JSON
cp "$app/.listing-kit/listing.json" "$fixture/saved"
cp "$meta/en-US/release_notes.txt" "$fixture/old-notes"
echo 'Staged notes' > "$meta/en-US/release_notes.txt"
cp "$meta/en-US/release_notes.txt" "$ra/en-US/release_notes.txt"
git -C "$app" add fastlane/metadata/en-US/release_notes.txt
cp "$fixture/old-notes" "$meta/en-US/release_notes.txt"
echo Remote > "$ra/$name"
echo 'local only' > "$meta/en-US/subtitle.txt"
git -C "$app" add fastlane/metadata/en-US/subtitle.txt
echo 'local conflict' > "$meta/en-US/keywords.txt"
echo 'store conflict' > "$ra/en-US/keywords.txt"
cp "$meta/en-US/marketing_url.txt" "$fixture/url" 2>/dev/null
rm "$ra/en-US/marketing_url.txt"
it "A2 rejects a conflicting plan id before contacting fastlane"
: > "$STUB_LOG"
run_lk publish --store apple --app-identifier disposable.apple --yes
assert_eq "$rc" 2
assert_contains "$out" "example.apple"
assert_contains "$out" "disposable.apple"
assert_eq "$(cat "$STUB_LOG")" ""

run_lk publish --store play --package-name disposable.play --yes
assert_eq "$rc" 2
assert_contains "$out" "example.play"
assert_contains "$out" "disposable.play"
assert_eq "$(cat "$STUB_LOG")" ""

it "three-way pull applies independent changes and preserves user work"
run_lk pull --store apple
assert_eq "$rc" 1
assert_contains "$out" conflict
assert_eq "$(cat "$meta/$name" 2>/dev/null)" Remote
assert_eq "$(cat "$meta/en-US/subtitle.txt")" "local only"
assert_eq "$(cat "$meta/en-US/keywords.txt")" "local conflict"
cmp -s "$meta/en-US/release_notes.txt" "$fixture/old-notes" && pass "unstaged edit over staged change preserved" || fail "unstaged edit lost"
cmp -s "$app/.listing-kit/listing.json" "$fixture/saved" && pass "plan untouched" || fail "plan changed"
cmp -s "$meta/en-US/marketing_url.txt" "$fixture/url" && pass "missing download retained" || fail "missing download deleted"
assert_eq "$(cat "$shots/en-US/01-hand.png")" keep
assert_eq "$(cat "$app/.listing-kit/flows/open.yaml")" flow
rm "$app/.listing-kit/listing.json" "$shots/en-US/01-hand.png"
mkdir -p "$remote/play" "$app/fastlane"
cp -R "$example/metadata/android" "$remote/play/metadata"
cp -R "$example/." "$app/fastlane/"
cp -R "$example/metadata/en-US/." "$ra/en-US/"
echo 'New name' > "$meta/$name"
mkdir -p "$meta/review_information"
for stem in demo_user demo_password; do echo fixture-only > "$meta/review_information/$stem.txt"; done
it "Apple text publish excludes review information"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 0
assert_contains "$out" "review_information/ excluded"
assert_not_contains "$out" "fixture-only"
rm "$meta/review_information/demo_user.txt" "$meta/review_information/demo_password.txt"
echo fixture-only > "$meta/review_information/notes.txt"
it "Apple text publish refuses age rating, unknown app files and category changes"
for file in age_rating_declaration.json arbitrary.txt secondary_category.txt; do
  echo GAMES > "$meta/$file"
  run_lk publish "${a[@]}" --yes
  assert_eq "$rc" 1
  assert_contains "$out" "App Store Connect"
  rm "$meta/$file"
done
it "disabled Apple preview lists exact upload command without uploading"
printf '%s\n' '{"app":{"ios":"wrong.apple"}}' > "$app/.listing-kit/listing.json"
run_lk publish "${a[@]}" --yes
rm "$app/.listing-kit/listing.json"
assert_eq "$(printf '%s\n' "$out" | grep -c 'unversioned plan (missing format)')" 1
assert_eq "$rc" 0
assert_contains "$out" "Apple uploads stay off pending the live test"
assert_not_contains "$out" "demo_user.txt"
assert_not_contains "$out" "demo_password.txt"
assert_contains "$out" "apple_text_upload.rb"
assert_contains "$out" "APP_IPHONE_67"
assert_ne "$(test -e "$fixture/sent" && echo yes)" yes
assert_file "$app/.listing-kit/publish.approved.json"
assert_contains "$out" "version 1.2.3 version-id PREPARE_FOR_SUBMISSION, AppInfo DEVELOPER_REJECTED"
assert_not_contains "$out" "info-id"
assert_not_contains "$out" "localization"
python3 "$HELPER_DIR/unit/fastlane_upload_argv.py" approval "$app/.listing-kit/publish.approved.json" && pass || fail "Apple approval target"
[ ! -e "$app/.listing-kit/publish.receipt.json" ] && pass "gated preview has no upload receipt" || fail "gated preview wrote an upload receipt"

it "A1 remote-only differences alongside a title edit never propose an overwrite"
touch "$fixture/reencode"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 0
assert_contains "$out" "never published from this repo"
assert_contains "$out" "apple_text_upload.rb"
assert_not_contains "$out" "--overwrite_screenshots"
rm "$fixture/reencode"

it "A6 default folders and their fallback values are excluded from publish"
cp -R "$shots/en-US" "$shots/default"
cp -R "$meta/en-US" "$meta/default"
mv "$meta/en-US/promotional_text.txt" "$fixture/concrete-promo"
echo 'default-only promo' > "$meta/default/promotional_text.txt"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 0
assert_contains "$out" "default values are not sent by publish"
assert_not_contains "$out" "metadata/default/"
assert_not_contains "$out" "metadata/en-US/promotional_text.txt changed"
mv "$fixture/concrete-promo" "$meta/en-US/promotional_text.txt"
rm -r "$shots/default" "$meta/default"

export SUPPLY_JSON_KEY="$fixture/play.json"
both=(--app-identifier example.apple --package-name example.play)
it "multi-store preview compares both stores and sends nothing without approval"
echo "Preview title" > "$meta/android/en-US/title.txt"
run_lk publish "${both[@]}"
assert_eq "$rc" 1
assert_contains "$out" "Apple uploads stay off pending the live test"
assert_contains "$out" "apple send"
assert_contains "$out" "play send"
assert_contains "$out" "+Preview title"
assert_contains "$out" "Publish not approved"
assert_ne "$(test -e "$fixture/sent" && echo yes)" yes
cp "$remote/play/metadata/en-US/title.txt" "$meta/android/en-US/title.txt"
it "A3 rejects unscoped, mismatched and multi-store overrides"
for override in 1 apple:disposable.apple play:example.apple; do
    LK_PUBLISH_UNVERIFIED="$override" run_lk publish "${a[@]}" --yes
    assert_ne "$rc" 0
    assert_contains "$out" "LK_PUBLISH_UNVERIFIED"
done
LK_PUBLISH_UNVERIFIED=apple:example.apple run_lk publish "${both[@]}" --yes
assert_ne "$rc" 0
assert_contains "$out" "LK_PUBLISH_UNVERIFIED"
assert_ne "$(test -e "$fixture/sent" && echo yes)" yes
export LK_PUBLISH_UNVERIFIED=apple:example.apple
it "noninteractive live publish needs approval"
run_lk publish "${a[@]}"
assert_eq "$rc" 1
it "A4 a held directory lock fails promptly"
python3 "$ROOT/tests/unit/fastlane_controls.py" lock "$lk" "$app" && pass || fail "lock contention"
for control in eof interrupt; do
    it "A4 $control at the confirmation prompt declines cleanly"
    rc=0
    out="$(python3 "$ROOT/tests/unit/fastlane_controls.py" "$control" "$lk" "$app" 2>&1)" || rc=$?
    assert_eq "$rc" 1
    assert_contains "$out" "not approved"
    assert_not_contains "$out" "Traceback"
done
it "a successor version with identical files invalidates the Apple approval"
touch "$fixture/version-race"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "confirm"
assert_ne "$(test -e "$fixture/sent" && echo yes)" yes
rm "$fixture/version-race"
it "changed remote invalidates approval before transfer"
touch "$fixture/race"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "confirm"
assert_ne "$(test -e "$fixture/sent" && echo yes)" yes
rm "$fixture/race"
it "modified approval copy invalidates the transfer"
touch "$fixture/tamper"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "approved files changed"
assert_ne "$(test -e "$fixture/sent" && echo yes)" yes
rm "$fixture/tamper"

it "a versioned plan appearing after approval stops upload"
printf '%s\n' '{"app":{"ios":"wrong.apple"}}' > "$app/.listing-kit/listing.json"
touch "$fixture/versioned-plan"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "Listing plan changed"
assert_ne "$(test -e "$fixture/sent" && echo yes)" yes
rm "$fixture/versioned-plan" "$app/.listing-kit/listing.json"
it "Ruby failure reports the missing locale and confirmed fields without captured API output"
mv "$app/Gemfile" "$fixture/project-gemfile"
touch "$fixture/missing-locale"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "missing locale fr-FR"
assert_contains "$out" "0 fields written"
assert_not_contains "$out" "private-response-marker"
assert_contains "$out" "Would run ruby "
rm "$fixture/missing-locale"
mv "$fixture/project-gemfile" "$app/Gemfile"
run_lk publish "${a[@]}" --resolve apple not-applied
assert_eq "$rc" 0

it "A1 scoped Apple upload preserves a console edit and re-encoded images"
cp "$rs/en-US/02_recipe-detail_iphone-large.png" "$rs/en-US/01_recipes_iphone-large.png"
touch "$fixture/reencode"
: > "$STUB_LOG"
: > "$fixture/sent"
printf '%s\n' '{"app":{"ios":"wrong.apple"}}' > "$app/.listing-kit/listing.json"
run_lk publish "${a[@]}" --yes
rm "$app/.listing-kit/listing.json"
assert_eq "$(printf '%s\n' "$out" | grep -c 'unversioned plan (missing format)')" 1
assert_eq "$rc" 0
assert_contains "$out" "uploads are enabled for this run by LK_PUBLISH_UNVERIFIED"
assert_eq "$(cat "$fixture/sent")" "apple $name"
assert_file "$app/.listing-kit/publish.approved.json"
assert_file "$app/.listing-kit/publish.receipt.json"
python3 "$HELPER_DIR/unit/fastlane_upload_argv.py" apple && pass || fail "Apple text-only command"
assert_contains "$out" "Cannot touch"
assert_contains "$out" "Would run bundle exec ruby "
assert_not_contains "$(cat "$STUB_LOG")" '"--overwrite_screenshots"'
cmp -s "$rs/en-US/01_recipes_iphone-large.png" "$rs/en-US/02_recipe-detail_iphone-large.png" && pass || fail "console edit lost"
cp "$example/screenshots/en-US/01_recipes_iphone-large.png" "$rs/en-US/01_recipes_iphone-large.png"
rm "$fixture/reencode"

it "A5 publish advances the pull ancestor and preserves the next local edit"
cp "$example/metadata/$name" "$meta/$name"
run_lk pull "${a[@]}"
assert_eq "$rc" 0
assert_eq "$(cat "$meta/$name")" "$(cat "$example/metadata/$name")"
cp "$ra/$name" "$meta/$name"

it "A1 pull records the whole local locale when the store has fewer screenshot slots"
cp -R "$meta/en-US" "$meta/fr-FR"
cp -R "$meta/fr-FR" "$ra/fr-FR"
cp -R "$shots/en-US" "$shots/fr-FR"
mkdir "$rs/fr-FR"
cp "$rs/en-US/01_recipes_iphone-large.png" "$rs/fr-FR/"
run_lk pull "${a[@]}"
assert_eq "$rc" 0
cp "$fixture/sent" "$fixture/before-publish"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 0
cmp -s "$fixture/sent" "$fixture/before-publish" && pass || fail "unchanged locale was sent"
rm -r "$meta/fr-FR" "$ra/fr-FR" "$shots/fr-FR" "$rs/fr-FR"

play_gallery="$remote/play/metadata/en-US/images/phoneScreenshots"
mv "$play_gallery" "$fixture/remote-gallery"
it "Play title-only upload retains a console gallery that was local-only at pull"
unset LK_PUBLISH_UNVERIFIED
run_lk pull "${p[@]}"
assert_eq "$rc" 0
mkdir "$play_gallery"
cp "$fixture/remote-gallery/02_recipe-detail.png" "$play_gallery/console.png"
title="$meta/android/en-US/title.txt"
play_store_title="$remote/play/metadata/en-US/title.txt"
pulled_title="$(cat "$play_store_title")"
printf '%s\r\n\n' "$pulled_title" > "$title"
: > "$STUB_LOG"
run_lk publish "${p[@]}" --yes
assert_eq "$rc" 0
assert_contains "$out" "no comparable changes"
assert_not_contains "$(cat "$STUB_LOG")" '"--skip_upload_apk"'
new_title="123456789012345678901234567890"
printf '%s\r\n' "$new_title" > "$title"
cp "$title" "$fixture/local-play-title"
printf 'Console edit' > "$play_store_title"
it "Play validates exactly the approved edit without applying it"
cp "$app/.listing-kit/remote.lock.json" "$fixture/before-validation.lock"
run_lk publish "${p[@]}" --resolve play applied --validate-only --yes
assert_eq "$rc" 2
run_lk publish "${p[@]}" --validate-only
assert_eq "$rc" 1
assert_contains "$out" "requires --yes"
run_lk publish "${both[@]}" --validate-only --yes
assert_eq "$rc" 2
assert_contains "$out" "Apple has no validate-only mode"
run_lk publish "${a[@]}" --validate-only --yes
assert_ne "$rc" 0
assert_contains "$out" "Apple has no validate-only mode"
for mode in default override; do
  if [ "$mode" = override ]; then export LK_PUBLISH_UNVERIFIED=play:example.play; fi
  SUPPLY_VALIDATE_ONLY=false run_lk publish "${p[@]}" --validate-only --yes
  assert_eq "$rc" 0
  assert_contains "$out" "validated, not applied"
  assert_eq "$(cat "$play_store_title")" "Console edit"
done
unset LK_PUBLISH_UNVERIFIED
assert_file "$fixture/validated"
assert_contains "$out" "play send"
assert_contains "$out" "+$new_title"
cmp -s "$fixture/before-validation.lock" "$app/.listing-kit/remote.lock.json" && pass || fail "validation advanced the baseline"
assert_eq "$(json_path "$app/.listing-kit/publish.receipt.json" "['stores']['play']['operations'][-1]['status']")" "validated"
run_lk publish "${p[@]}"
assert_eq "$rc" 1
assert_contains "$out" "Publish not approved"
assert_eq "$(cat "$play_store_title")" "Console edit"

it "a failed Play upload leaves the approved change unsent"
touch "$fixture/fail-play"
run_lk publish "${p[@]}" --validate-only --yes
assert_eq "$rc" 1
assert_eq "$(json_path "$app/.listing-kit/publish.receipt.json" "['stores']['play']['operations'][-1]['status']")" validation-incomplete
run_lk publish "${p[@]}" --yes
assert_eq "$rc" 1
assert_eq "$(cat "$fixture/sent")" "apple $name"
rm "$fixture/fail-play"
it "--expect-send refuses a publish whose files differ from the approved list"
digest="$(python3 -c 'import hashlib,sys; print(hashlib.sha256(sys.argv[1].encode()).hexdigest())' "$new_title")"
sent_before="$(cat "$fixture/sent")"
run_lk publish "${p[@]}" --yes --expect-send "$digest metadata/en-US/full_description.txt"
assert_eq "$rc" 1
assert_contains "$out" "files to send differ from --expect-send"
assert_eq "$(cat "$fixture/sent")" "$sent_before"
assert_contains "$out" "baseline unchanged"
run_lk publish "${p[@]}" --yes --expect-send "$digest metadata/en-US/title.txt" --expect-send "$digest metadata/en-US/short_description.txt"
assert_eq "$rc" 1
assert_contains "$out" "files to send differ from --expect-send"
assert_eq "$(cat "$fixture/sent")" "$sent_before"
run_lk publish "${p[@]}" --yes --expect-send "not-a-sha metadata/en-US/title.txt"
assert_eq "$rc" 2
assert_contains "$out" "expected --expect-send"
it "a fresh unchanged baseline closes a failed Play upload and retries"
run_lk publish "${p[@]}" --yes --expect-send "$digest metadata/en-US/title.txt"
assert_eq "$rc" 0
assert_eq "$(cat "$fixture/sent")" "$(printf 'apple %s\nplay en-US/title.txt' "$name")"
assert_contains "$out" "Files to send match --expect-send"
assert_contains "$out" "--- last pull/metadata/en-US/title.txt"
assert_contains "$out" "-$pulled_title"
assert_contains "$out" "+$new_title"
assert_contains "$out" "--- fresh download/metadata/en-US/title.txt"
assert_contains "$out" "-Console edit"
digest="$(python3 -c 'import hashlib,sys; print(hashlib.sha256(sys.argv[1].encode()).hexdigest())' "$new_title")"
assert_contains "$out" "play send $digest metadata/en-US/title.txt"
assert_eq "$(json_path "$app/.listing-kit/publish.receipt.json" "['stores']['play']['operations'][-1]['files']['metadata/en-US/title.txt']")" "$digest"
assert_eq "$(json_path "$app/.listing-kit/publish.receipt.json" "['stores']['play']['operations'][-2]['status']")" "not-applied"
cmp -s "$title" "$fixture/local-play-title" && pass || fail "local Play bytes changed"
for mode in publish validate; do
  extra=(); [ "$mode" = validate ] && extra=(--validate-only)
  run_lk publish "${p[@]}" ${extra[@]+"${extra[@]}"} --yes --expect-send "$digest metadata/en-US/title.txt"
  assert_eq "$rc" 1
  assert_contains "$out" "Nothing to send, but --expect-send listed files"
done
python3 "$HELPER_DIR/unit/fastlane_upload_argv.py" play && pass || fail "Play text-only command"
for flag in skip_upload_apk skip_upload_aab skip_upload_images skip_upload_changelogs skip_upload_screenshots; do
  assert_contains "$(cat "$STUB_LOG")" "\"--$flag\""
done
rm -r "$play_gallery"
mv "$fixture/remote-gallery" "$play_gallery"
it "approved Play publish runs supply without a live-test override"
echo 'Approved Play title' > "$title"
: > "$STUB_LOG"
run_lk publish "${p[@]}" --yes
assert_eq "$rc" 0
python3 "$HELPER_DIR/unit/fastlane_upload_argv.py" play && pass || fail "expected supply run for the approved title"
assert_eq "$(cat "$play_store_title")" "Approved Play title"

cp "$app/.listing-kit/remote.lock.json" "$fixture/pre-upload.lock"
assert_eq "$(json_path "$app/.listing-kit/publish.receipt.json" "['stores']['play']['operations'][-1]['sendForReview']")" False

it "Play refuses automatic review until explicitly approved"
echo 'Consent test title' > "$title"
printf '%s\n' 'SECRET-stub The query parameter changesNotSentForReview must not be set' > "$fixture/auto-review"
run_lk publish "${p[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "this app sends changes for review automatically; rerun with --send-for-review to accept that"
assert_not_contains "$out" "SECRET-stub"
assert_ne "$(cat "$play_store_title")" "Consent test title"
run_lk publish "${p[@]}" --send-for-review --yes
assert_eq "$rc" 0
assert_contains "$out" "send for review"
assert_not_contains "$out" "--changes_not_sent_for_review"
assert_eq "$(json_path "$app/.listing-kit/publish.receipt.json" "['stores']['play']['operations'][-1]['sendForReview']")" True
assert_eq "$(cat "$play_store_title")" "Consent test title"
rm "$fixture/auto-review"
export LK_PUBLISH_UNVERIFIED=apple:example.apple
it "unchanged Apple whitespace does not send copy; changed screenshot restores whole locale"
printf '  New name \n' > "$meta/$name"
cp "$shots/en-US/02_recipe-detail_iphone-large.png" "$shots/en-US/01_recipes_iphone-large.png"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 0
assert_contains "$out" "every screenshot set"
digest="$(python3 -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest()[:12])' "$shots/en-US/01_recipes_iphone-large.png")"
assert_contains "$out" "changed $digest screenshots/en-US/01_recipes_iphone-large.png"
assert_contains "$out" "screenshots/en-US/02_recipe-detail_iphone-large.png"
assert_contains "$(cat "$STUB_LOG")" '"--overwrite_screenshots"'
assert_eq "$(grep -c '^apple en-US/.*png$' "$fixture/sent" 2>/dev/null)" 8
it "a locale with Apple TV files reports the Apple TV route before asking for a selector"
cp "$app/.listing-kit/remote.lock.json" "$fixture/before-tv.lock"
cp "$app/.listing-kit/publish.receipt.json" "$fixture/before-tv.receipt"
fake_png "$shots/appleTV/en-US/01_home_tv.png" 1920 1080
cp "$shots/en-US/01_recipes_iphone-large.png" "$fixture/saved-iphone.png"
cp "$shots/en-US/02_recipe-detail_iphone-large.png" "$shots/en-US/01_recipes_iphone-large.png"
fake_png "$shots/en-US/01_recipes_iphone-large.png" 1320 2868
run_lk publish "${a[@]}" --screenshots apple:en-US:APP_IPHONE_67 --yes
assert_eq "$rc" 1
assert_contains "$out" "Apple TV screenshots cannot be published yet"
assert_not_contains "$out" "--screenshots apple:en-US:APP_APPLE_TV"
assert_not_contains "$out" "Restoring this Apple locale"
rm -r "$shots/appleTV"
cp "$fixture/saved-iphone.png" "$shots/en-US/01_recipes_iphone-large.png"
cp "$fixture/before-tv.lock" "$app/.listing-kit/remote.lock.json"
cp "$fixture/before-tv.receipt" "$app/.listing-kit/publish.receipt.json"
it "A1 receipt prevents repeat overwrite if the lock predates the successful send"
cp "$fixture/pre-upload.lock" "$app/.listing-kit/remote.lock.json"
touch "$fixture/reencode"
echo 'Another title' > "$meta/$name"
: > "$fixture/sent"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 0
assert_eq "$(cat "$fixture/sent")" "apple $name"
rm "$fixture/reencode"
it "old and unknown state formats refuse pull and preserve working edits"
for file in remote.lock.json publish.receipt.json; do
  mv "$app/.listing-kit/$file" "$fixture/saved-$file"
  for format in 1 999; do
    printf '{"format":%s,"stores":{}}\n' "$format" > "$app/.listing-kit/$file"
    run_lk pull "${a[@]}"
    assert_eq "$rc" 1
    assert_contains "$out" "delete"
    assert_contains "$out" "$file"
    assert_contains "$out" "pull again"
  done
  printf '%s\n' '{"format":2,"stores":{"apple":{"identity":{"app":"example.apple","selector":"editable version (deliver default)"},"files":{}}}}' > "$app/.listing-kit/$file"
  run_lk pull "${a[@]}"
  assert_eq "$rc" 1
  assert_contains "$out" "delete"
  assert_contains "$out" "$file"
  assert_not_contains "$out" "Traceback"
  mv "$fixture/saved-$file" "$app/.listing-kit/$file"
done
unset LK_PUBLISH_UNVERIFIED

it "Play gallery and release-note operations isolate replacement scopes"
mkdir -p "$meta/android/en-US/changelogs"
echo notes > "$meta/android/en-US/changelogs/44.txt"
echo unrelated > "$meta/android/en-US/changelogs/45.txt"
cp "$meta/android/en-US/images/phoneScreenshots/02_recipe-detail.png" "$meta/android/en-US/images/phoneScreenshots/01_recipes.png"
: > "$fixture/sent"
mkdir -p "$remote/play/metadata/en-US/changelogs"
echo other > "$remote/play/metadata/en-US/changelogs/45.txt"
run_lk publish "${p[@]}" --version-code 44 --yes
assert_eq "$rc" 1
assert_contains "$out" "complete"
assert_eq "$(cat "$fixture/sent")" ""
rm "$remote/play/metadata/en-US/changelogs/45.txt"
echo old > "$remote/play/metadata/en-US/changelogs/44.txt"
mkdir -p "$remote/play/metadata/fr-FR/changelogs"
echo autre > "$remote/play/metadata/fr-FR/changelogs/45.txt"
run_lk publish "${p[@]}" --version-code 44 --yes
assert_eq "$rc" 1
assert_contains "$out" "fr-FR"
assert_eq "$(cat "$fixture/sent")" ""
mv "$remote/play/metadata/fr-FR/changelogs/45.txt" "$remote/play/metadata/fr-FR/changelogs/44.txt"
run_lk publish "${p[@]}" --version-code 44 --yes
assert_eq "$rc" 1
assert_contains "$out" "would clear another translation"
rm -r "$remote/play/metadata/fr-FR"
run_lk publish "${p[@]}" --version-code 44 --yes
assert_eq "$rc" 0
assert_contains "$(cat "$fixture/sent")" "changelogs/44.txt"
assert_not_contains "$(cat "$fixture/sent")" "45.txt"
assert_not_contains "$(cat "$fixture/sent")" "featureGraphic"
assert_contains "$(cat "$STUB_LOG")" '"--skip_upload_metadata"'
it "A5 the baseline contains every file sent in the Play operation"
python3 - "$app/.listing-kit" <<'PYLOCK'
import json, sys
from pathlib import Path
state = Path(sys.argv[1])
def entry(name):
    return json.loads((state / name).read_text())["stores"]["play"]
sent = entry("publish.receipt.json")["operations"][-1]["files"]
assert sent and sent.items() <= entry("remote.lock.json")["files"].items()
PYLOCK
[ "$?" = 0 ] && pass || fail "incomplete publish baseline"

it "A1 a stale download cannot repeat a completed release-note replacement"
rm "$remote/play/metadata/en-US/changelogs/44.txt"
: > "$fixture/sent"
run_lk publish "${p[@]}" --version-code 44 --yes
assert_eq "$rc" 0
assert_eq "$(cat "$fixture/sent")" ""
export LK_PUBLISH_UNVERIFIED=apple:example.apple
it "an unmapped downloaded Apple gallery blocks destructive replacement"
mkdir -p "$rs/unexpected/gallery"
cp "$rs/en-US/01_recipes_iphone-large.png" "$rs/unexpected/gallery/unknown.png"
cp "$shots/en-US/03_shopping_iphone-large.png" "$shots/en-US/01_recipes_iphone-large.png"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "hand-upload folder"
rm -r "$rs/unexpected"
it "B7 failed Apple overwrite explains potential loss and recovery"
touch "$fixture/fail-apple"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "gallery may now be empty"
assert_contains "$out" "App Store Connect"
rm "$fixture/fail-apple"
# A different download cannot close a failed overwrite automatically.
echo "Console name" > "$ra/$name"
run_lk publish "${a[@]}" --resolve apple not-applied --yes
assert_eq "$rc" 0
assert_eq "$(json_path "$app/.listing-kit/publish.receipt.json" "['stores']['apple']['operations'][-1]['status']")" "not-applied"
cp "$meta/$name" "$ra/$name"

it "A4 a timed-out download kills the entire child group"
touch "$fixture/hang-download"
LK_FASTLANE_TIMEOUT=1 run_lk pull "${a[@]}"
assert_eq "$rc" 1
assert_contains "$out" "timed out"
rm "$fixture/hang-download"

it "A4 a timed-out upload requires a fresh review even with --yes"
touch "$fixture/hang-upload"
LK_FASTLANE_TIMEOUT=2 run_lk publish "${a[@]}" --yes
assert_eq "$rc" 0
assert_contains "$out" "still waiting"
assert_contains "$(cat "$fixture/receipt-at-launch")" '"status": "pending"'
rm "$fixture/hang-upload" "$fixture/orphan"
it "a text-only upload still times out"
echo 'Timeout title' > "$meta/$name"
touch "$fixture/hang-upload"
LK_FASTLANE_TIMEOUT=2 run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "outcome unknown"
rm "$fixture/hang-upload"
run_lk publish "${a[@]}" --resolve apple applied --yes
assert_eq "$rc" 0
# The operator checked the live version; a stale readback cannot re-send its text.
: > "$fixture/sent"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 0
assert_eq "$(cat "$fixture/sent")" ""
cp "$ra/$name" "$meta/$name"
cp "$shots/en-US/02_recipe-detail_iphone-large.png" "$shots/en-US/01_recipes_iphone-large.png"
touch "$fixture/interrupt-before"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 130
rm "$fixture/interrupt-before"
echo '{"apple":{"en-US":{"screenshots":{"iPhone Dynamic Island (medium display)":6}}}}' > "$app/.listing-kit/asset-plan.json"
: > "$fixture/sent"
: > "$STUB_LOG"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "outcome unknown"
assert_contains "$out" "APP_IPHONE_67"
assert_contains "$(cat "$STUB_LOG")" "download_screenshots"
assert_eq "$(cat "$fixture/sent")" ""
assert_ne "$(test -e "$fixture/orphan" && echo yes)" yes
rm "$app/.listing-kit/asset-plan.json"

it "ambiguous uploads still require explicit resolution on subsequent retries"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "--resolve apple"
it "a pending locale permits an independently approved gallery in another locale"
cp -R "$shots/en-US" "$shots/fr-FR"
cp -R "$meta/en-US" "$meta/fr-FR"
cp -R "$meta/en-US" "$ra/fr-FR"
run_lk publish "${a[@]}" --screenshots apple:fr-FR --yes
assert_eq "$(grep -c '^apple fr-FR/.*png$' "$fixture/sent")" 8
assert_not_contains "$(cat "$fixture/sent")" "apple en-US"
rm -r "$shots/fr-FR" "$meta/fr-FR" "$ra/fr-FR"
: > "$fixture/sent"
run_lk publish "${a[@]}" --resolve apple --yes
assert_ne "$rc" 0
assert_eq "$(cat "$fixture/sent")" ""
touch "$fixture/deny"
run_lk publish "${a[@]}" --yes
assert_ne "$rc" 0
assert_contains "$out" "--resolve apple"
assert_eq "$(cat "$fixture/sent")" ""
run_lk publish "${a[@]}" --resolve apple not-applied --yes
assert_eq "$rc" 0
rm "$fixture/deny"

it "applied resolution accepts a re-encoded gallery and prevents repeat overwrites"
touch "$fixture/interrupt-upload" "$fixture/reencode"
run_lk publish "${a[@]}" --screenshots apple:en-US --yes
assert_eq "$rc" 130
assert_not_contains "$out" "Traceback"
assert_contains "$(cat "$fixture/receipt-at-launch")" '"status": "pending"'
rm "$fixture/interrupt-upload"
assert_eq "$(grep -c '^apple en-US/.*png$' "$fixture/sent")" 8
: > "$fixture/sent"
run_lk publish "${a[@]}" --screenshots apple:en-US --yes
assert_eq "$rc" 1
assert_contains "$out" "upload outcome unknown"
run_lk publish "${a[@]}" --resolve apple applied --yes
assert_eq "$rc" 0
assert_eq "$(json_path "$app/.listing-kit/publish.receipt.json" "['stores']['apple']['operations'][-1]['status']")" done
run_lk publish "${a[@]}" --screenshots apple:en-US --yes
assert_eq "$rc" 0
rm "$fixture/reencode"
assert_eq "$(cat "$fixture/sent")" ""
sleep 2
assert_ne "$(test -e "$fixture/interrupted-orphan" && echo yes)" yes

it "validate checks the selected asset plan before comparing"
echo '{"apple":{"en-US":{"screenshots":{"iPhone Dynamic Island (medium display)":6}}}}' > "$app/.listing-kit/asset-plan.json"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "LISTING HAS FAILURES"
rm "$app/.listing-kit/asset-plan.json"
it "publish preview validates derived headers and ignores the obsolete Apple plan"
cp "$fixture/saved" "$app/.listing-kit/listing.json"
python3 - "$app/.listing-kit/listing.json" <<'PYPLAN'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
d = json.loads(p.read_text())
d["graphics"] = {"apple": {"header-16x9": {"headline": {"en-US": "Hello"}}}}
d["platforms"]["hasWatchApp"] = True
d["targets"].append(dict(id="watch", store="apple", slot="watch", size=[422, 514],
                         state="deferred", reason="Watch runtime unavailable"))
p.write_text(json.dumps(d))
PYPLAN
fake_png "$shots/en-US/01_one_iphone-medium.png" 1206 2622
echo 'ignored' > "$app/.listing-kit/asset-plan.json"
run_lk publish --store apple
assert_eq "$rc" 1
assert_contains "$out" "planned Apple header en-US/header-16x9.png: MISSING"
assert_contains "$out" "cannot defer required screenshot class: Apple Watch"
rm "$app/.listing-kit/asset-plan.json"

it "text-only Apple preview validates the active Vision console set"
cp "$fixture/saved" "$app/.listing-kit/listing.json"
python3 - "$app/.listing-kit/listing.json" <<'PYPLAN'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
d = json.loads(p.read_text())
d["platforms"]["hasVisionApp"] = True
d["targets"].append(dict(id="vision", store="apple", slot="vision-pro", size=[3840,2160], state="active"))
p.write_text(json.dumps(d))
PYPLAN
fake_png "$app/store-assets/apple/en-US/screenshots/vision-pro/console-capture.png" 3840 2160
run_lk publish --store apple
assert_eq 0 "$rc"
assert_not_contains "$out" "no Apple Vision Pro screenshots"

it "publish preview sees native Watch evidence even with an explicit tablet flag"
cp -R "$ROOT/tests/fixtures/platforms/iphone/App.xcodeproj" "$app/"
python3 - "$app/.listing-kit/listing.json" "$app/App.xcodeproj/project.pbxproj" <<'PYPLAN'
import json, sys
from pathlib import Path
project = Path(sys.argv[2])
project.write_text(project.read_text().replace("SDKROOT = iphoneos;", "SDKROOT = iphoneos; WATCHOS_DEPLOYMENT_TARGET = 10.0;"))
p = Path(sys.argv[1])
d = json.loads(p.read_text())
d["targets"][-1] = dict(id="watch", store="apple", slot="watch", size=[422,514], state="deferred", reason="Watch later")
d["platforms"] = {"supportsIpad":False}
p.write_text(json.dumps(d))
PYPLAN
run_lk publish --store apple
assert_eq 1 "$rc"
assert_contains "$out" "cannot defer required screenshot class: Apple Watch"
remove_fixture "$app/App.xcodeproj" "$app/store-assets/apple/en-US/screenshots/vision-pro"

it "active console target protects every Apple set in its locale"
cp "$fixture/saved" "$app/.listing-kit/listing.json"
python3 - "$app/.listing-kit/listing.json" <<'PYPLAN'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["targets"].append(dict(d["targets"][0], id="manual", upload="console"))
json.dump(d, open(p, "w"))
PYPLAN
fake_png "$app/store-assets/apple/en-US/screenshots/iphone-di-medium/manual.png" 1206 2622
fake_png "$shots/en-US/01_one_iphone-medium.png" 1206 2622
fake_png "$rs/en-US/01_remote_medium.png" 1179 2556
: > "$fixture/sent"
run_lk publish --store apple --screenshots apple:en-US --yes
[[ "$out" == *"hand-upload folder"* ]] || echo "$out"
assert_eq "$rc" 1
assert_contains "$out" "hand-upload folder"
assert_eq "$(cat "$fixture/sent")" ""
it "custom plan paths publish active screenshots and exclude explicitly held locales"
python3 - "$app/.listing-kit/listing.json" <<'PYPLAN'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["targets"].pop()
d["targets"].append(dict(d["targets"][0], id="later", locales=["fr-FR"], state="deferred", status="held", reason="later"))
d["targets"][0]["locales"] = ["en-US"]
d["targets"].append(dict(d["targets"][0], id="held", status="held", suffix="held"))
d["locales"].append("fr-FR")
d["trees"] = {"apple":{"fastlaneDir":"ios/store","metadata":"ios/copy","screenshots":"ios/images"}}
json.dump(d, open(p, "w"))
PYPLAN
mkdir -p "$app/ios/copy" "$app/ios/images/en-US"
cp -R "$meta/en-US" "$app/ios/copy/en-US"
cp -R "$meta/en-US" "$app/ios/copy/fr-FR"
cp "$meta"/*.txt "$app/ios/copy/"
cp "$shots/en-US/01_one_iphone-medium.png" "$app/ios/images/en-US/"
rm -r "$rs/en-US"
mkdir "$rs/en-US"
cp "$app/ios/images/en-US/01_one_iphone-medium.png" "$rs/en-US/01_remote_medium.png"
mv "$app/.listing-kit/remote.lock.json" "$fixture/previous.lock"
mv "$app/.listing-kit/publish.receipt.json" "$fixture/previous.receipt"
run_lk publish --yes
assert_eq "$rc" 0
assert_contains "$out" "never published from this repo"
assert_eq "$(cat "$fixture/sent")" ""
fake_png "$rs/en-US/01_remote_medium.png" 1179 2556
run_lk publish --yes
assert_eq "$rc" 0
assert_eq "$(cat "$fixture/sent")" ""
run_lk publish --screenshots apple:en-US:APP_IPHONE_61 --yes
assert_eq "$rc" 0
assert_contains "$out" "new "
assert_contains "$(cat "$fixture/sent")" "apple en-US/01_one_iphone-medium.png"
: > "$fixture/sent"
echo 'Changed active title' > "$app/ios/copy/$name"
echo 'Held' > "$app/ios/copy/fr-FR/name.txt"
echo 'held' > "$app/ios/images/en-US/untracked.png"
run_lk publish --yes
[ "$rc" = 0 ] || echo "$out"
assert_eq "$rc" 0
assert_eq "$(cat "$fixture/sent")" "apple $name"

it "publish requires iPad screenshots when the app declares iPad support"
mv "$app/.listing-kit/listing.json" "$fixture/phone-plan.json"
python3 - "$fixture/phone-plan.json" > "$app/.listing-kit/listing.json" <<'PYPLAN'
import json, sys
with open(sys.argv[1]) as source:
    plan = json.load(source)
plan["platforms"]["supportsIpad"] = True
json.dump(plan, sys.stdout)
PYPLAN
: > "$fixture/sent"
run_lk publish --yes
assert_eq "$rc" 1
assert_contains "$out" 'no iPad 13" screenshots'
assert_eq "$(cat "$fixture/sent")" ""
mv "$fixture/phone-plan.json" "$app/.listing-kit/listing.json"

it "publish validates referenced flows before contacting the store"
echo '-----BEGIN PRIVATE KEY-----' > "$app/.listing-kit/flows/open.yaml"
n_before="$(wc -l < "$STUB_LOG")"
run_lk publish --yes
assert_eq "$rc" 1
assert_not_contains "$(tail -n +$((n_before + 1)) "$STUB_LOG")" "download_metadata"
echo flow > "$app/.listing-kit/flows/open.yaml"
it "setup verifies actual access and keeps diagnostics free of credential bytes"
touch "$fixture/deny"
run_lk fastlane setup --store apple
assert_eq "$rc" 1
assert_contains "$out" "forbidden"
assert_not_contains "$out" "SECRET-stub-apple-material"
rm "$fixture/deny"
rm "$app/.listing-kit/listing.json"
it "credential-bearing source is rejected before the listing validator sees the upload view"
cp "$meta/en-US/description.txt" "$fixture/description"
printf '%s\n' '-----BEGIN PRIVATE KEY-----' > "$meta/en-US/description.txt"
run_lk publish "${a[@]}" --yes
assert_eq "$rc" 1
assert_contains "$out" "Credential-like content"
assert_not_contains "$out" "listing-kit validating"
mv "$fixture/description" "$meta/en-US/description.txt"
it "repo-wide scan finds even ignored unrelated credential files"
touch "$fixture/repo/elsewhere.p8"
run_lk pull "${p[@]}"
assert_eq "$rc" 1
rm "$fixture/repo/elsewhere.p8"
cp "$fixture/play.json" "$fixture/repo/extensionless"
run_lk pull "${a[@]}"
assert_eq "$rc" 1
rm "$fixture/repo/extensionless"
cp "$fixture/play.json" "$fixture/repo/renamed.json"
run_lk pull "${a[@]}"
assert_eq "$rc" 1
assert_not_contains "$(cat "$STUB_LOG" "$fixture/console")" SECRET-stub
assert_not_contains "$(cat "$fixture/console")" "test@example.org"
it "missing fastlane returns installation and manual instructions"
printf '#!/bin/sh\nexit 127\n' > "$STUB_BIN/fastlane"
rm "$fixture/repo/renamed.json"
run_lk fastlane setup "${a[@]}"
assert_eq "$rc" 3
assert_contains "$out" "install"
assert_contains "$out" "scripts/handoff/handoff.py"
it "offline CI contract exercises the option inventory without store keys"
contract="$(python3 "$ROOT/tests/contract/fastlane_cases.py" 2>/dev/null)" || contract=""
assert_contains "$contract" "overwrite_screenshots"
assert_contains "$contract" "skip_upload_changelogs"
assert_file "$ROOT/tests/contract/fastlane.rb"
assert_file "$ROOT/.github/workflows/fastlane.yml"
it "secret scan standalone mode catches extensionless repository keys"
cp "$fixture/play.json" "$fixture/repo/extensionless"
rc=0
bash "$SCRIPTS/lib/secret-scan.sh" --store-credentials "$fixture/repo" >/dev/null 2>&1 || rc=$?
assert_eq "$rc" 1
summary
