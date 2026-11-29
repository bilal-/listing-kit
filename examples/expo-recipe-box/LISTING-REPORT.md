# Recipe Box — listing-kit run report

Historical capture from October 2026, using listing-kit 0.4.0 and Expo SDK 57. The [example README](README.md) describes the current capture and links to its plan.

## Run environment

- **Platforms:** iOS (App Store) **and** Android (Google Play).
- **Devices:**
  - iPhone 17 Pro Max simulator (iOS 26.5) → **6.9"**, **1320×2868**.
  - iPad Pro 13-inch (M5) simulator → **2064×2752** (required because `ios.supportsTablet: true`),
    switched to *Full Screen Apps* so no window grabber appears.
  - `pixel_8` emulator (Android 16, API 36) → native 1080×2400, cropped to **1080×1920** (9:16) for Play's 2:1 limit and promotion bar.
- **Stack detected:** Expo / React Native (managed, Expo SDK 57), Expo Router.
- **Build:** Release on both platforms (`xcodebuild -configuration Release` for the
  simulator `.app`, reused on the iPad; `./gradlew assembleRelease` for Android).
- **Drive:** Maestro flows in [`.listing-kit/flows/`](.listing-kit/flows), tapping
  accessibility labels from a clean launch and asserting real content on each screen.
- **Status bars:** sanitized with `sanitize-status-bar.sh` (9:41, full battery, Wi-Fi).
- **Locale:** en-US.

## Assets produced

| Asset | Count | Format | Status |
|---|---|---|---|
| iPhone 6.9" screenshots | 4 | 1320×2868, RGB 24-bit no-alpha | ✅ |
| iPad 13" screenshots | 4 | 2064×2752, RGB 24-bit no-alpha | ✅ |
| Android phone screenshots | 4 | 1080×1920 (9:16), RGB 24-bit no-alpha | ✅ (meets Play's promotion bar: 4 at ≥1080 px, 9:16) |
| Play feature graphic | 1 | 1024×500, RGB 24-bit no-alpha, `images/featureGraphic.png` | ✅ |
| Play icon | 1 | 512×512, 32-bit PNG (alpha is allowed for the icon), `images/icon.png` | ✅ |
| App Store + Play copy | — | within all limits | ✅ |
| Privacy policy | — | [`PRIVACY.md`](PRIVACY.md), linked from `privacy_url.txt` | ✅ |
| App icon artwork | — | Expo placeholder | ⚠️ replace before a real submission |

Every screenshot went through `normalize-screenshot.sh` (raw `simctl`/`adb` output
is 32-bit RGBA, which both stores reject). `validate-listing.sh`: **22 passed,
0 warnings, 0 failures**; secret scan clean for the listing and the flows.

### Character-limit validation

| Store | Field | Used / Limit |
|---|---|---|
| App Store | name / subtitle / promo / keywords / description | 23/30 · 28/30 · 85/170 · 79/100 bytes · 671/4000 |
| Play | title / short / full | 23/30 · 75/80 · 671/4000 |

## Not yet generated (next actions)

- **Android tablet (7"/10") screenshots:** optional for Play. Needs a tablet AVD
  (e.g. `pixel_tablet`).
- **Apple Watch / Wear OS:** no watch target, so not applicable.
- **App icon artwork:** still the Expo placeholder.
- **Localization:** en-US only.

## Dogfooding findings (fed back into the skill)

From the first run (May 2026):

1. **Maestro device selection:** pass `--device <udid|serial>` on multi-device
   machines. → `references/driving/maestro.md`.
2. **`clearState` vs. the Expo dev client:** it wipes the Metro URL, so capture from
   a **release** build. → `references/driving/maestro.md`.
3. **Play aspect ratio:** phone captures taller than 2:1 must be cropped (now to 9:16, which also meets the promotion bar). → compose
   crops planned Play phone shots; see `references/stores/google-play.md`.
4. **Screenshot format:** raw captures are RGBA and must be flattened. →
   `normalize-screenshot.sh`.
5. **iPad required with `supportsTablet`.** → `references/stores/apple-app-store.md`.

From the October 2026 re-run:

6. **iOS deep links raise "Open in app?"**, and Maestro can't dismiss it reliably.
   The flows now tap accessibility labels instead. → `references/driving/maestro.md`.
7. **`expo run:ios` leaves that same alert** by opening a dev-client URL after
   installing. Reboot the simulator or build with `xcodebuild`. → `maestro.md`.
8. **iPadOS 26 window grabber** appears in screenshots unless the simulator uses
   *Full Screen Apps*. → `maestro.md`.
9. **Android status bar:** the SDK 57 template draws light icons (invisible on this
   light UI), so the app now sets `<StatusBar style="dark" />`. Android 16 demo mode
   also shows a "3G" label and Safety Center's shield icon; `sanitize-status-bar.sh`
   now hides the mobile icon and system icons, and snoozes notifications on
   emulators. The iOS battery is set to `discharging` at 100% so it has no
   charging bolt. → `references/stacks/react-native-expo.md`, `sanitize-status-bar.sh`.
