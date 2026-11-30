# Seeding the drift watch

From the repository root, run `python3 skills/listing-kit/scripts/specs/drift.py update --fetch`
once to seed this directory with digests of the upstream pages. Review and commit
the JSON files. Until then, the weekly check reports each missing baseline.
The small pages in `tests/fixtures/drift/` include synthetic examples and trimmed upstream markup for offline tests.

In HTML digests, a segment over 80 characters keeps a short prefix and the first
10 hex digits of its SHA-256. The fingerprint covers the full extracted segment.
Sizes, dates, limits and short labels remain readable. The fastlane digests keep
the structured constant values.
