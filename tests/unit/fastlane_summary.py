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


if __name__ == "__main__":
    unittest.main()
