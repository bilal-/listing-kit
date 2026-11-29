"""Select the screenshots visible in each store and bind them to upload slots."""

import os
from pathlib import Path
from typing import NamedTuple, Optional

import imginfo
import listing
import specs


class Shot(NamedTuple):
    path: Path
    platform: str
    slot: Optional[dict]
    size: tuple
    error: str = ""
    manual: bool = False


def active(root, store, locale, rules, deferred=(), nonempty=os.path.getsize, tree=None, suffixes=None):
    root = Path(root)
    tree = tree if tree is not None else listing.paths(root)[store]
    if store == "apple":
        for platform, directory in listing.apple_screenshot_dirs(tree["screenshots"], locale, rules):
            paths = [Path(p) for p in listing.images(directory) if nonempty(p)]
            framed = any(p.stem.lower().endswith("_framed") for p in paths)
            for path in paths:
                size = imginfo.image_info(path)[:2]
                relative = path.relative_to(tree["screenshots"])
                slot = specs.apple_slot_for_file(rules, *size, str(relative), suffixes)
                if framed and not path.stem.lower().endswith("_framed") and not (slot and slot["id"] == "watch"):
                    continue
                error = ""
                if platform == "appleTV" and slot and slot["id"] == "vision-pro":
                    error = (f"{path.name}: deliver files a 3840x2160 path containing 'vision' as Apple Vision Pro; "
                             "rename this Apple TV screenshot")
                elif (not slot or platform == "appleTV" and slot.get("folder") != platform
                      # deliver accepts iMessage only for iPhone and iPad displays, not Duo or 3.5-inch.
                      or platform == "iMessage" and not (slot["id"].startswith(("iphone-", "ipad-"))
                                                         and not slot["id"].startswith(("iphone-duo-", "iphone-home-3-5")))):
                    error = "{}: {}x{} is not an App Store screenshot size for this folder".format(path.name, *size)
                elif (list(size) in slot.get("consoleOnlySizes", []) or
                      (slot.get("orientation") != "fixed" and list(reversed(size)) in slot.get("consoleOnlySizes", []))):
                    error = "{}: fastlane cannot classify {}x{}; use the console route".format(path.name, *size)
                # Folder errors come first: a deferred slot must not hide a file deliver would misfile.
                if not error and slot["id"] in deferred:
                    continue
                yield Shot(path, "iMessage" if platform == "iMessage" else "", slot, size, error)
    else:
        directory = tree["metadata"] / locale / "images"
        for slot in specs.slots(rules, store):
            if slot.get("folder"):
                for name in listing.images(directory / slot["folder"]):
                    if nonempty(name):
                        yield Shot(Path(name), "", slot, imginfo.image_info(name)[:2])

    directory = tree["storeAssets"] / locale / "screenshots"
    if directory.is_dir():
        for folder in sorted(directory.iterdir()):
            if not folder.is_dir() or folder.name.startswith("."):
                continue
            slot = specs.slot(rules, store, folder.name)
            if not slot:
                yield Shot(folder, "", None, (), f"{folder}: unknown {store} slot {folder.name}", True)
                continue
            for name in listing.images(folder):
                if not nonempty(name):
                    continue
                size = imginfo.image_info(name)[:2]
                fits = (slot in specs.apple_slots_for_size(rules, *size) if store == "apple"
                        else not any(specs.play_size_errors(slot, *size)))
                if not fits:
                    yield Shot(Path(name), "", slot, size,
                               f"{name} does not fit {store.title()} slot {folder.name}", True)
                elif slot["id"] not in deferred:
                    yield Shot(Path(name), "", slot, size, manual=True)
