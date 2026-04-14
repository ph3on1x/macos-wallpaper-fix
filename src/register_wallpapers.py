#!/usr/bin/env python3
"""Register custom video wallpapers in macOS Tahoe's aerial wallpaper system.

Adds custom videos to entries.json so they appear in System Settings > Wallpaper
under a "Custom Videos" category alongside Apple's built-in aerials.
"""

import argparse
import json
import subprocess
import sys
import uuid as uuid_mod
from pathlib import Path

AERIALS_BASE = Path.home() / "Library/Application Support/com.apple.wallpaper/aerials"
MANIFEST_PATH = AERIALS_BASE / "manifest/entries.json"
VIDEOS_DIR = AERIALS_BASE / "videos"
THUMBNAILS_DIR = AERIALS_BASE / "thumbnails"

CUSTOM_CAT_ID = "D0000001-CCCC-4000-A000-000000000001"
CUSTOM_SUBCAT_ID = "D0000001-CCCC-4000-A000-000000000002"


def generate_thumbnail(video_path: Path, thumbnail_path: Path) -> bool:
    """Extract a frame from the video as a PNG thumbnail."""
    result = subprocess.run(
        ["ffmpeg", "-y", "-i", str(video_path), "-ss", "00:00:02",
         "-frames:v", "1", str(thumbnail_path)],
        capture_output=True
    )
    return result.returncode == 0


def load_manifest() -> dict:
    with open(MANIFEST_PATH, "r") as f:
        return json.load(f)


def save_manifest(data: dict) -> None:
    with open(MANIFEST_PATH, "w") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)


def ensure_custom_category(data: dict) -> None:
    """Add the Custom Videos category if it doesn't exist."""
    existing_ids = {c["id"] for c in data["categories"]}
    if CUSTOM_CAT_ID in existing_ids:
        return

    data["categories"].append({
        "id": CUSTOM_CAT_ID,
        "localizedNameKey": "Custom Videos",
        "localizedDescriptionKey": "Custom Videos",
        "representativeAssetID": "",
        "preferredOrder": len(data["categories"]),
        "previewImage": "",
        "subcategories": [{
            "id": CUSTOM_SUBCAT_ID,
            "localizedNameKey": "Custom",
            "localizedDescriptionKey": "Custom Videos",
            "representativeAssetID": "",
            "preferredOrder": 0,
            "previewImage": "",
        }]
    })


def add_video(data: dict, video_path: Path) -> str:
    """Add a video to the wallpaper system. Returns the assigned UUID."""
    video_uuid = str(uuid_mod.uuid4()).upper()
    name = video_path.stem.replace("-", " ").replace("_", " ").title()

    # Copy video
    dest_video = VIDEOS_DIR / f"{video_uuid}.mov"
    dest_video.write_bytes(video_path.read_bytes())

    # Generate thumbnail
    dest_thumb = THUMBNAILS_DIR / f"{video_uuid}.png"
    if not generate_thumbnail(dest_video, dest_thumb):
        print(f"  Warning: Could not generate thumbnail for {video_path.name}", file=sys.stderr)

    # Update representative asset IDs
    for cat in data["categories"]:
        if cat["id"] == CUSTOM_CAT_ID:
            if not cat["representativeAssetID"]:
                cat["representativeAssetID"] = video_uuid
                cat["previewImage"] = f"file://{dest_thumb}"
            for sub in cat.get("subcategories", []):
                if sub["id"] == CUSTOM_SUBCAT_ID and not sub["representativeAssetID"]:
                    sub["representativeAssetID"] = video_uuid
                    sub["previewImage"] = f"file://{dest_thumb}"

    data["assets"].append({
        "id": video_uuid,
        "shotID": str(uuid_mod.uuid4()).upper(),
        "localizedNameKey": name,
        "accessibilityLabel": name,
        "showInTopLevel": True,
        "includeInShuffle": True,
        "preferredOrder": len([a for a in data["assets"] if CUSTOM_CAT_ID in a.get("categories", [])]),
        "pointsOfInterest": {},
        "previewImage": f"file://{dest_thumb}",
        "url-4K-SDR-240FPS": f"file://{dest_video}",
        "categories": [CUSTOM_CAT_ID],
        "subcategories": [CUSTOM_SUBCAT_ID],
    })

    return video_uuid


def remove_video(data: dict, name_or_uuid: str) -> bool:
    """Remove a custom video by name or UUID."""
    to_remove = None
    for asset in data["assets"]:
        if CUSTOM_CAT_ID not in asset.get("categories", []):
            continue
        if asset["id"] == name_or_uuid or asset["localizedNameKey"].lower() == name_or_uuid.lower():
            to_remove = asset
            break

    if not to_remove:
        return False

    vid = VIDEOS_DIR / f"{to_remove['id']}.mov"
    thumb = THUMBNAILS_DIR / f"{to_remove['id']}.png"
    vid.unlink(missing_ok=True)
    thumb.unlink(missing_ok=True)

    data["assets"] = [a for a in data["assets"] if a["id"] != to_remove["id"]]
    return True


def list_custom(data: dict) -> list:
    """List all custom video wallpapers."""
    return [a for a in data["assets"] if CUSTOM_CAT_ID in a.get("categories", [])]


def restart_wallpaper():
    subprocess.run(
        ["/usr/bin/killall", "Wallpaper", "WallpaperAgent",
         "WallpaperAerialsExtension", "WallpaperImageExtension",
         "WallpaperLegacyExtension"],
        capture_output=True
    )


def main():
    parser = argparse.ArgumentParser(description="Manage custom aerial wallpapers on macOS Tahoe")
    sub = parser.add_subparsers(dest="command")

    add_cmd = sub.add_parser("add", help="Add video(s) as custom wallpapers")
    add_cmd.add_argument("videos", nargs="+", help="Path(s) to .mov video files")

    rm_cmd = sub.add_parser("remove", help="Remove a custom wallpaper")
    rm_cmd.add_argument("name", help="Name or UUID of the wallpaper to remove")

    sub.add_parser("list", help="List custom wallpapers")

    sub.add_parser("restore", help="Restore original entries.json (removes all custom entries)")

    args = parser.parse_args()

    if not args.command:
        parser.print_help()
        sys.exit(1)

    if args.command == "restore":
        manifest_tar = AERIALS_BASE / "manifest.tar"
        if manifest_tar.exists():
            subprocess.run(["tar", "xf", str(manifest_tar), "entries.json"],
                          cwd=str(AERIALS_BASE / "manifest"))
            # Remove custom video files
            data = load_manifest()
            for asset in list_custom(data):
                (VIDEOS_DIR / f"{asset['id']}.mov").unlink(missing_ok=True)
                (THUMBNAILS_DIR / f"{asset['id']}.png").unlink(missing_ok=True)
            restart_wallpaper()
            print("Restored original entries.json and removed custom files.")
        else:
            print("Error: manifest.tar not found", file=sys.stderr)
            sys.exit(1)
        return

    data = load_manifest()

    if args.command == "list":
        customs = list_custom(data)
        if not customs:
            print("No custom wallpapers registered.")
        else:
            for a in customs:
                vid = VIDEOS_DIR / f"{a['id']}.mov"
                size = f"{vid.stat().st_size / 1024 / 1024:.1f}MB" if vid.exists() else "missing"
                print(f"  {a['localizedNameKey']:40s} {a['id']}  ({size})")
        return

    if args.command == "add":
        ensure_custom_category(data)
        for video_path_str in args.videos:
            video_path = Path(video_path_str)
            if not video_path.exists():
                print(f"Error: {video_path} not found", file=sys.stderr)
                continue
            video_uuid = add_video(data, video_path)
            name = video_path.stem.replace("-", " ").replace("_", " ").title()
            print(f"  Added: {name} ({video_uuid})")

        save_manifest(data)
        restart_wallpaper()
        print("\nDone. Open System Settings > Wallpaper to select your custom videos.")
        return

    if args.command == "remove":
        if remove_video(data, args.name):
            save_manifest(data)
            restart_wallpaper()
            print(f"Removed: {args.name}")
        else:
            print(f"Not found: {args.name}", file=sys.stderr)
            sys.exit(1)


if __name__ == "__main__":
    main()
