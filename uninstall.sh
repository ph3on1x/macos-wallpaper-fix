#!/bin/bash
set -euo pipefail

PLIST_NAME="com.user.wallpaper-fix.plist"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
BIN_DIR="$HOME/bin"

echo "=== Uninstalling macOS Custom Wallpaper Fix ==="

# Stop and remove launch agent
launchctl unload "$LAUNCH_AGENTS/$PLIST_NAME" 2>/dev/null && echo "Launch agent stopped." || true
rm -f "$LAUNCH_AGENTS/$PLIST_NAME" && echo "Launch agent removed."

# Remove binaries
rm -f "$BIN_DIR/wallpaper_fix" "$BIN_DIR/convert_wallpaper"
echo "Binaries removed."

echo ""
read -p "Remove custom wallpapers from System Settings? [y/N] " answer
if [[ "$answer" =~ ^[Yy]$ ]]; then
    SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
    python3 "$SCRIPT_DIR/src/register_wallpapers.py" restore
fi

echo ""
echo "Uninstall complete."
