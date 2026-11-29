"""Publish preview and receipt behavior, with no store access."""
import re
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "skills/listing-kit/scripts/fastlane"))
import lk_fastlane as lk
import screenshots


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

    def test_summary_inspects_each_local_and_downloaded_screenshot_once(self):
        self.store.name = "apple"
        key = "screenshots/en-US/01.png"
        for inventory, name in ((self.local, "local.png"), (self.remote, "remote.png")):
            path = self.root / name
            path.write_bytes(b"image")
            inventory.shots[key] = path
        with patch.object(lk.imginfo, "image_info", return_value=(1290, 2796)) as inspect:
            self.summary()
        self.assertEqual([call.args[0] for call in inspect.call_args_list],
                         [self.local.shots[key], self.remote.shots[key]])

    def test_ipad_console_size_in_app_and_imessage_folders(self):
        rules = lk.specs.load()
        tree = {"screenshots": self.root / "screenshots", "storeAssets": self.root / "assets"}
        for folder in ("en-US", "iMessage/en-US"):
            path = tree["screenshots"] / folder / "01.png"
            path.parent.mkdir(parents=True)
            path.write_bytes(b"test")
        console = tree["storeAssets"] / "en-US/screenshots/ipad-11/01.png"
        console.parent.mkdir(parents=True)
        console.write_bytes(b"test")
        for size in ((1512, 2316), (2316, 1512)):
            with patch.object(lk.imginfo, "image_info", return_value=size):
                rows = list(screenshots.active(self.root, "apple", "en-US", rules, tree=tree))
            self.assertEqual(len(rows), 3)
            for row in rows:
                if row.path == console:
                    self.assertFalse(row.error)
                else:
                    self.assertIn("console", row.error)

    def test_fastlane_slot_sizes_match_deliver(self):
        known = set.union(*lk.DELIVER_SIZES.values())
        for slot in lk.specs.slots(lk.specs.load(), "apple"):
            if slot["upload"] != "fastlane":
                continue
            for size in slot["sizes"]:
                orientations = [tuple(size)]
                if slot.get("orientation") != "fixed":
                    orientations.append(tuple(reversed(size)))
                for orientation in orientations:
                    self.assertEqual(orientation in known, size not in slot.get("consoleOnlySizes", []),
                                     (slot["id"], orientation))

    def test_publish_keeps_misfiled_tv_image_for_validation(self):
        self.store.name = "apple"
        self.store.rules = lk.specs.load()
        self.store.trees = {"metadata": self.root / "metadata", "screenshots": self.root / "screenshots"}
        shot = self.store.trees["screenshots"] / "appleTV/en-US/television.png"
        shot.parent.mkdir(parents=True)
        shot.write_bytes(b"image")
        legacy = self.root / lk.apple_assets.LEGACY
        legacy.parent.mkdir()
        legacy.write_text('{"apple":{"en-US":{"deferredScreenshots":{"Apple Vision Pro":"later"}}}}')
        with patch.object(lk.imginfo, "image_info", return_value=(3840, 2160)):
            inventory, _ = lk.working_inventory(self.store)
        self.assertIn("screenshots/appleTV/en-US/television.png", inventory.shots)

    def test_tv_restore_error_precedes_unpublished_ipad_selector(self):
        self.store.name = "apple"
        self.store.screenshots = (("en-US", "APP_IPHONE_67"),)
        sizes = {"ipad.png": (2048, 2732), "tv.png": (1920, 1080), "phone.png": (1290, 2796)}
        for name in sizes:
            path = self.root / name
            path.write_bytes(b"image")
            self.local.shots["screenshots/en-US/" + name] = path
        with patch.object(lk.imginfo, "image_info", side_effect=lambda path: sizes[path.name]):
            with self.assertRaises(ValueError) as error:
                self.summary()
        self.assertEqual(str(error.exception), lk.APPLE_TV_HINT)

    def test_contract_matrix_and_documented_audits_cover_verified_versions(self):
        root = Path(__file__).resolve().parents[2]
        workflow = (root / ".github/workflows/fastlane.yml").read_text()
        matrix = re.search(r"^ +version: \[(.+)\]$", workflow, re.M).group(1)
        versions = [v.strip().strip("'") for v in matrix.split(",")]
        self.assertEqual(versions, lk.VERIFIED_FASTLANE + ["latest"])
        credentials_doc = (root / "docs/CREDENTIALS.md").read_text()
        header = next(line for line in credentials_doc.splitlines() if "Verified in the released gems" in line)
        self.assertEqual(re.findall(r"fastlane ([\d.]+)", header), list(reversed(lk.VERIFIED_FASTLANE)))


if __name__ == "__main__":
    unittest.main()
