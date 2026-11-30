# Third-party notices

## Fonts and lettering

- **Inter 4.1.** Copyright (c) 2016 The Inter Project Authors. The bundled font is `skills/listing-kit/assets/fonts/Inter.ttf`. The full SIL Open Font License 1.1 accompanies it. [Inter release](https://github.com/rsms/inter/releases/tag/v4.1) · [OFL.txt](skills/listing-kit/assets/fonts/OFL.txt)
- **Archivo.** The wordmarks in `brand/` use outlined Archivo lettering by Omnibus-Type, licensed under the SIL Open Font License 1.1. No Archivo font file ships with listing-kit. The brand builder downloads the font at a pinned commit. [Brand builder](brand/tools/build.py)
- Example screenshots show system-rendered emoji from Apple Color Emoji on iOS and Noto Color Emoji on Android. The Noto font uses the SIL Open Font License 1.1.

## Code of conduct

The listing-kit code of conduct shortens the pledge and standards and adapts enforcement for this project. Coraline Ada Ehmke's Contributor Covenant 2.1 is licensed under Creative Commons Attribution 4.0 International. [Contributor Covenant 2.1](https://www.contributor-covenant.org/version/2/1/code_of_conduct/) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

## Store rules and tools

`skills/listing-kit/specs/stores.json`, `skills/listing-kit/specs/digests/` and `tests/fixtures/drift/` record sizes, limits, dates and field names from [Apple Developer](https://developer.apple.com/news/upcoming-requirements/), [App Store Connect Help](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/), [Google Play Console Help](https://support.google.com/googleplay/android-developer/answer/9866151) and [fastlane source](https://raw.githubusercontent.com/fastlane/fastlane/master/supply/lib/supply.rb).

Users install the runtime tools separately. The kit does not bundle fastlane, Maestro, ImageMagick, Chrome, Chromium, Edge, Brave, Python or Ruby.

## Trademarks

Apple, iPhone, iPad, Apple TV and App Store are trademarks of Apple Inc. Android, Google Play and Flutter are trademarks of Google LLC. Expo is a trademark of 650 Industries, Inc. Maestro is a trademark of mobile.dev. The fastlane trademark belongs to its respective owners. listing-kit is independent and has no affiliation with or endorsement from these owners.

## MIT notices

`tests/fixtures/drift/fastlane-supply.rb` trims constant lists from `supply/lib/supply.rb`. The fastlane digests record upstream constants. The fastlane adapter also uses upstream display mappings. [fastlane 2.242.0 license](https://github.com/fastlane/fastlane/blob/2.242.0/LICENSE)

Copyright (c) 2015-2022 The Fastlane Authors

The Expo example retains project configuration from create-expo-app.

Copyright (c) 2015-present 650 Industries, Inc. (aka Expo)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
