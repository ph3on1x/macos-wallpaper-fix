# macOS Custom Video Wallpaper Fix

Set any video as a **live wallpaper and lock screen** on macOS Tahoe (26+), with proper playback on every lock/unlock cycle.

## The Problem

macOS Tahoe lets you set aerial videos as animated wallpapers that play on both the desktop and lock screen. However, **custom videos freeze after the first unlock** — you see the video once, then it becomes a static image on all subsequent locks.

Apple's built-in aerials work perfectly every time.

## Root Cause

A bug in `WallpaperExtensionKit`'s `VideoPlayer` state machine. When `WallpaperAgent` sends `activityState = active` after a previous `inactive` transition (unlock → re-lock), the player's internal state (`ramp`, `preroll`) isn't properly reset for non-Apple entries. Apple's own aerials work because `WallpaperAerialsExtension` handles them through `ShuffleWallpaper` which correctly manages re-activation.

## The Fix

A lightweight daemon (~20 lines of Swift) that listens for `com.apple.screenIsLocked` and restarts `WallpaperAerialsExtension`. The restart happens **during the lock animation**, so the brief reinitialization is completely hidden — no visible flicker. By the time the lock screen renders, the extension is fresh and plays the video correctly.

## Requirements

- macOS 26 (Tahoe) or later
- Xcode Command Line Tools (`xcode-select --install`)
- ffmpeg (for video conversion): `brew install ffmpeg`

## Quick Start

```bash
# Clone and install
git clone https://github.com/YOUR_USERNAME/macos-wallpaper-fix.git
cd macos-wallpaper-fix
chmod +x install.sh uninstall.sh
./install.sh

# Convert your video to the correct format
convert_wallpaper my_video.mov my_wallpaper.mov

# Register it as a wallpaper
python3 src/register_wallpapers.py add my_wallpaper.mov

# Open System Settings > Wallpaper > Custom Videos and select it
```

## Video Conversion

Custom videos must be converted to the correct format before registration. The `convert_wallpaper` tool handles this:

```bash
convert_wallpaper input.mov output.mov
```

This produces a file with:
- HEVC Main 10 profile (10-bit color)
- `hvc1` codec tag
- Native Apple QuickTime metadata (`Core Media Video` handler)
- No audio track

### Fixing Black Screen Issues

Some source videos have non-uniform PTS (presentation timestamps) that cause a black screen. Fix by normalizing timestamps first:

```bash
ffmpeg -i input.mov -an -c:v libx264 -crf 16 -vsync cfr -r 30 \
  -video_track_timescale 30000 normalized.mov
convert_wallpaper normalized.mov output.mov
```

**How to tell if you need this:** If `convert_wallpaper` produces a file that shows up as a black screen in System Settings, run:

```bash
ffprobe -select_streams v:0 -show_entries packet=pts_time -of csv=p=0 input.mov | head -5
```

The timestamps should start at `0.000000` and be exact multiples of the frame interval (e.g., `0.033333` for 30fps). If you see offsets like `0.013000`, normalize first.

## Managing Wallpapers

```bash
# Add one or more videos
python3 src/register_wallpapers.py add video1.mov video2.mov

# List registered custom wallpapers
python3 src/register_wallpapers.py list

# Remove a custom wallpaper by name
python3 src/register_wallpapers.py remove "My Video Name"

# Restore original Apple entries (removes all custom wallpapers)
python3 src/register_wallpapers.py restore
```

## Uninstall

```bash
./uninstall.sh
```

This removes the daemon, binaries, and optionally restores the original wallpaper manifest.

## How It Works

### Architecture

```
~/Library/Application Support/com.apple.wallpaper/aerials/
  manifest/
    entries.json          # Wallpaper registry (custom entries added here)
  videos/
    <UUID>.mov            # Video files
  thumbnails/
    <UUID>.png            # Preview images for System Settings
```

### Components

1. **`wallpaper_fix`** — A background daemon (Launch Agent) that listens for `com.apple.screenIsLocked` and restarts `WallpaperAerialsExtension` (hidden by the lock animation). After the extension respawns, it posts Darwin notifications to nudge `WallpaperAgent` into re-acquiring both lock screen and desktop contexts. Nothing happens on unlock — zero visual disruption.

2. **`convert_wallpaper`** — A Swift tool using `AVAssetWriter` to encode videos with native Apple metadata. This avoids issues caused by ffmpeg/Handbrake-produced files having incorrect handler names (`VideoHandler` instead of `Core Media Video`), wrong vendor IDs (`FFMP`), or missing QuickTime atoms (`tapt`, `sgpd`, `cslg`).

3. **`register_wallpapers.py`** — A Python script that manages `entries.json`, adding custom videos as a new "Custom Videos" category visible in System Settings alongside Apple's built-in aerials.

### What We Tried (and Why It Didn't Work)

During development, we exhaustively tested encoding approaches:

| Approach | Result |
|---|---|
| Handbrake H.264 output | Freeze + wrong codec |
| ffmpeg HEVC with `hvc1` tag | Freeze (wrong metadata: `VideoHandler`, `FFMP`) |
| avconvert native HEVC | Freeze (correct metadata, but VideoPlayer bug) |
| Swift AVAssetWriter HEVC Main 10 | Freeze (identical to Apple's format on paper) |
| 4K upscale + 240fps interpolation | Freeze (matched Apple's resolution/framerate) |
| Binary-patched time_base (1/240000) | Freeze |
| x265 with temporal layers | Freeze |
| Killing WallpaperAerialsExtension on **unlock** | Works but heavy visible flicker |
| Killing WallpaperAerialsExtension on **lock** | Lock screen works, but desktop goes black |
| Killing WallpaperAgent on **lock** | Inconsistent — sometimes lock screen or desktop fails |
| Kill extension on lock + SIGHUP agent on unlock | Works but 0.5s grey flash on unlock |
| Kill extension on lock + Darwin notifications | Both work, no flicker |

The freeze is not caused by encoding — it's a state machine bug in Apple's `WallpaperExtensionKit` framework that only affects non-Apple aerial entries. The fix kills `WallpaperAerialsExtension` on lock (hidden by the lock animation), then posts Darwin notifications (`com.apple.wallpaper`, `com.apple.wallpaper.aerialactivity.update`, `com.apple.desktop`) to nudge `WallpaperAgent` into re-acquiring both desktop and lock screen contexts when the extension respawns. Nothing happens on unlock — zero visual disruption.

## License

MIT
