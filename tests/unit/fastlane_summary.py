"""Publish preview and receipt behavior, with no store access."""
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "skills/listing-kit/scripts/fastlane"))
import lk_fastlane as lk


class Preview(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.store = lk.Store("play", "example", self.root, {}, {}, {}, {}, "production", "44")
        self.local = lk.Inventory({}, {}, {})
        self.remote = lk.Inventory({}, {}, {})
        self.state = lk.baseline(self.store, [])

    def summary(self):
        return lk.summary(self.store, self.local, self.remote, self.state)

    def test_completed_notes_show_later_console_edit(self):
        key = "metadata/en-US/changelogs/44.txt"
        local = self.root / "44.txt"
        local.write_text("Approved notes")
        live = self.root / "download.txt"
        live.write_text("Edited in Play Console")
        self.local.text[key] = local
        self.local.working_text_hashes[local] = lk.file_hash(local)
        self.remote.text[key] = live
        self.remote.listing_locales.add("en-US")
        self.state["publishedNotes"] = {"44": {key: lk.file_hash(local)}}
        self.assertEqual(self.summary(), {key: local})

    def test_manual_apple_confirmation_belongs_to_approved_version(self):
        self.store.name = "apple"
        key = "metadata/en-US/description.txt"
        local = self.root / "description.txt"
        local.write_text("Approved description")
        live = self.root / "download.txt"
        live.write_text("Other description")
        self.local.text[key] = local
        self.remote.text[key] = live
        digest = lk.sha(lk.comparable("apple", local.read_bytes()))
        operation = dict(store="apple", appleVersion={"id": "A"}, operation="op",
                         completedAt="today", resolvedAt="today", files={key: digest}, ancestors={key: digest}, galleries={})
        lk.apply_publication(self.state, operation)
        self.remote.apple_version = {"id": "A"}
        self.assertEqual(self.summary(), {})
        self.remote.apple_version = {"id": "B"}
        self.assertEqual(self.summary(), {key: local})
        # Old lock files contain confirmations without a version ID.
        self.state.pop("confirmedAppleVersion", None)
        self.assertEqual(self.summary(), {key: local})


if __name__ == "__main__":
    unittest.main()
