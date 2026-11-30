# Changelog

Notable changes to listing-kit. Versions follow the plugin manifest
(`.claude-plugin/plugin.json`).

## Unreleased

### Project

- Added third-party notices and original Recipe Box icons. Store-rule snapshots now keep facts and fingerprints for long passages.

## 0.6.2 (2026-11-29)

### Store publishing

- Play publishing is on. Each run still previews every file and diff and sends only an approved list. Apple uploads stay off.

## 0.6.1 (2026-11-29)

### Store publishing

- A Play translation edited in the console after a publish now shows in the preview. Before, a matching receipt hid it.
- A manually confirmed Apple upload covers only the version it was approved for, so a later editable version is compared again.
- Publish reads the approved hold rule from the plan, so coverage counts, staging and console-image checks always use the same targets.
- Apple writes accept only the fastlane versions the contract tests cover. That list is now in one file, `scripts/fastlane/verified-versions.txt`, which the CI matrix, docs, `doctor` and the `ci init` templates all read.
- The Apple TV restore message appears before any request for a gallery selector. A misfiled Apple TV screenshot stays in the publish validation copy, so validation can report it.
- Each local and downloaded screenshot is inspected once per publish summary, down from twice.

### Rules and validation

- iPad 11" screenshots at 1512×2316 (portrait or landscape) fail on the fastlane route, because fastlane deliver cannot classify that size. `plan check` reports it and says to set `"upload": "console"` on the target. They pass on the console route.
- A malformed `.listing-kit/listing.json` still produces a review page. Review and validate check the default layout and show the error, instead of stopping.
- Detect recognizes legacy WatchKit 2 app targets as watch apps.
- `detect`, `validate` and the review hook use one rule to decide which files count as listing content.
- The review hook reads staged image headers as strictly as validate. It rejects animated PNGs, bad header checksums, unsupported formats, oversized images and malformed JPEG framing.
- Validation decodes each PNG once, not up to three times.

### Composition and capture

- `compose --preview` keeps the valid cards when one input or template fails. An unsupported or symlinked icon gets its own error card. A missing browser exits with status 3.
- The capture crop check follows the template's CSS `object-fit`, and no longer crashes on a device wrapper with no image.
- Capture picks the matching watchOS, tvOS and visionOS simulator runtimes, and boots the newest available one.
- `compose` honors `LK_NO_IMAGEMAGICK`, and `doctor` finds browsers the same way compose does.
- The iPhone Duo preflight accepts an app root and reads that app's rule overrides.

### Command and CI

- `ci init` workflows and the review hook also run when `app.json`, an Xcode project, an `Info.plist` file (including names such as `App-Info.plist`), `AndroidManifest.xml`, Gradle files or the fastlane directories change.
- Removed the unused `visual-diff.sh` and `grant-permissions.sh` scripts, the `normalize-screenshot.sh --play` mode, and the `play-crop` command in `specs.py`.
- CI checks that every shipped shell script parses under macOS Bash 3.2, and the docs test now covers every skill reference page.

## 0.6.0 (2026-11-29)

### Review page

- `listing-review.html` is redesigned with listing-kit branding: a verdict and counts summary, a needs-attention list, App Store and Google Play preview cards per locale, length meters, a screenshot lightbox and dark mode. It is still one offline file, and the validator transcript is kept verbatim.
- The review page no longer contains the app's absolute local path. It names the app relative to its git repository (or by folder name outside one), including in validator diagnostics, so a committed page does not reveal your home folder. The terminal still prints the full path to the written file.

### Store publishing

- `publish --expect-send '<sha256> <file>'` (repeatable) refuses unless the files to send match an approved preview exactly.

- Fastlane failures now print fixed Play and App Store Connect diagnostics. Verbose response bodies, URLs and fastlane error text stay out of CI logs.

- Publish previews list every staged file and its SHA-256, with unified text diffs against the last pull. Play compares and stages text without trailing newlines.
- Protected CI jobs and local runs can validate an approved Play edit with `publish --validate-only`. Its receipt records validation separately from publication. Real uploads remain gated for both stores.
- Interrupted uploads accept an explicit `--resolve STORE applied|not-applied` outcome in CI. An unchanged readback after a failed fastlane command permits retry. Apple screenshot replacement waits through the normal timeout.
- Apple text sends use Spaceship to update staged fields on existing localizations and optional copyright. The preview lists the write scope. Real Play sends fail if Google rejects a review hold. Explicit `--send-for-review` consent is previewed and recorded. Clearing a Play video requires per-locale plan consent.

### Existing listings

- Detect finds Android application modules directly in workspace app folders, shows both native siblings with a root plan example, and prints paths for configured or detected stores.
- Plan check shows where flat Play artwork belongs under the configured metadata directory. Validate and review name missing planned output files. Empty listings fail validation.

- Doctor identifies unversioned plans and reports the installed hook status. Detect and validate can inspect the existing listing while the maintainer ports the plan. Detect also reports declared Play phone coverage separately from device capability evidence.
- Compose filters previews and dry runs by target and screen. Preview labels missing captures alongside available artwork. Targets can read archived PNGs through `rawPattern`, and bundled feature and header graphics support start alignment and per-graphic spacing.
- Review and handoff preserve localized image descriptions. The manual upload guide includes Play console fields and completed receipt entries. Validation explains that other repository tools may still use the old Apple coverage file.
- Validation fails when a planned output is missing or a Play screenshot count differs from the plan.
- Handoff writes the upload index and exits non-zero when the package is incomplete.

### Composition

- Framed screenshots can place captions below the device with `caption-bottom` or over an edge-to-edge capture with `full-bleed`.

- Apps can keep marketing templates, styles and assets in `.listing-kit/templates/`. Create a starter with `listing-kit template new <name>`. Plan checks include source locations, preview embeds the rendered PNG, and template edits use the existing restyle approval.

### Rules and validation

- Validation checks optional App Review contact details and Play video URLs. Validation and the Git review hook reject demo credential files, including empty ones. The hand-upload index lists the App Review fields and each store’s rating questionnaire.

- Validation, review, handoff and publish previews use `listing.json` for Apple screenshot counts, headers and deferrals. Older listings can still use their Apple asset plan.
- Store fields, locales, slot sizes, upload routes and dated requirements live in one rules file. It supplies validation and the generated reference tables and supports app-local overrides.
- Validation reports platform evidence, supports submission-date and iOS SDK checks, and checks image structure and decoding when ImageMagick is available. A weekly drift check reports changed upstream facts or unreadable sources.

### Plan and capture

- Plan format 2 is stable. Newer plans report the required and supported formats and ask you to update listing-kit.
- Format 2 records targets, ordered screens, locales, flow overrides and split fastlane roots. Plan commands check it and print capture jobs and output paths.
- Capture selects simulators or emulators, runs Maestro flows and saves checked raw PNGs. It supports manual navigation, device pins, job selection and a dry run.

### Marketing screenshots

- Compose renders framed shots, bands, panels and store graphics from local assets. It can preview the plan in HTML. Content and style keys avoid unnecessary redraws. A style-only redraw requires explicit approval.

### Hand-upload folder

- Handoff builds an indexed Apple and Play upload folder with text, ordered screenshots, graphics and console destinations. Rebuilds check for changed files before replacing the folder.

### Fastlane commands

- Apple pull recognizes the optional localized Apple TV privacy policy, secondary category and four subcategory files in deliver downloads.
- Setup checks read access using external credential paths. Pull merges downloaded text against a baseline and saves remote screenshot references.
- Publish validates a scratch copy, compares listings and previews the proposed command and gallery replacements. Uploads are disabled for both stores pending live tests.

### Command and CI

- A weekly and manually dispatched macOS job runs the Expo example from checked-in captures through compose, validation, review, and handoff. Run it locally with `bash tests/e2e/example.sh`.

- The launcher exposes plan, capture, compose, validation, review, hook and delivery commands. CI templates generate listing checks, review artifacts and manual store jobs for GitHub or GitLab.
- The marketplace metadata and Gemini manifest come from the plugin manifest. Gemini uses on-demand skill loading. Contributor instructions and installation instructions now have separate homes.
- Tests check the version badge, the example's validation status, documented commands and the plan example.

### Safety fixes

- The review hook scans staged inputs and blocks credential findings and incomplete scans. Fixture Git commands run with isolated configuration.
- Compose checks ownership and content hashes before replacing files, recovers interrupted writes and moves unchanged stale outputs to the held directory.

### Fixes before 0.6.0

- Python 3.8 works again, as documented. Publish and the review page used 3.9-only calls. CI now runs the suite on Python 3.8.
- Apple TV outputs are written to `screenshots/appleTV/<locale>/`, the folder fastlane deliver reads. Validate fails on `<locale>/appleTV/` and names the move. A 3840×2160 TV screenshot whose path contains "vision" is rejected, since deliver files it as Apple Vision Pro.
- Publish refuses to send Apple TV screenshots. deliver would treat them as iOS screenshots and replace that locale's iOS sets. Upload them in App Store Connect for now.
- `plan check` rejects a bundled template on the wrong kind of output, for example `panel` on a framed screenshot or `band` on a feature graphic.
- Validate checks Play locales that have only console screenshots, including the per-type maximum, and the review page lists them without a plan.
- A Play graphic named, for example, `images/Icon.png` fails validation with a rename hint. fastlane supply needs the exact name on case-sensitive systems.
- Validate fails a case variant next to a Play graphic, such as `FeatureGraphic.jpg` beside `featureGraphic.png`, which handoff already rejected. Publish takes graphic names from the store rules, including overrides.
- iMessage screenshots must be at an iPhone or iPad size that fastlane deliver accepts.
- `setup` keeps the working key when a new key is refused.
- `ci init --provider gitlab --force` replaces its own `.gitlab-ci.yml`. It writes the include file beside a pipeline it cannot read.
- Status bar sanitizing quotes notification keys safely in the device shell.

## 0.5.0 (2026-10-07)

- Apple upload slots are validated by exact size: a large-display iPhone
  screenshot no longer fills the required medium-display slot.
- Apple header assets under `store-assets/apple/<locale>/`, validated and shown
  on the review page.
- `.listing-kit/asset-plan.json` records the approved Apple screenshot sets and
  headers, with deferrals; store-required sets cannot be deferred.
- iPhone Duo sizes, with a preflight that defers Duo capture when the tooling is
  missing.
- `capture-ios.sh` rejects wrong-size and blank captures before replacing a file.
- The commit hook refreshes `listing-review.html` when any staged listing input
  changes, including creative asset folders, flows and app configuration.
- Malformed URLs and non-UTF-8 copy are reported without breaking the review page.
- The asset plan and creative asset folders are scanned for credentials.
- Brand kit and logo set; project site at listing-kit.bilal.sh; Codex install
  instructions; `docs/ARCHITECTURE.md` replaces the earlier plans and specs.

## 0.4.0 (2026-10-04)

- Truncated PNGs are rejected, and ImageMagick is checked per operation.
- Play phone screenshots are cropped to 9:16, and promotion eligibility is
  checked by aspect ratio.
- The secret scan catches more current credential formats and stops flagging
  ordinary copy.
- One locale inventory is shared by the validator and the review page.
- Maestro flows are committed; the skill drives by accessibility labels rather
  than deep links.
- `python3` is listed as a requirement.

## 0.3.1 and earlier

See the [release list](https://github.com/bilal-/listing-kit/releases).
