#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="$HOME/bin"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
PLIST_NAME="com.user.wallpaper-fix.plist"

echo "=== macOS Custom Wallpaper Fix ==="
echo ""

# Check macOS version
sw_vers_major=$(sw_vers -productVersion | cut -d. -f1)
if [ "$sw_vers_major" -lt 26 ]; then
    echo "Warning: This tool is designed for macOS 26 (Tahoe) or later."
    echo "Your version: $(sw_vers -productVersion)"
    echo ""
fi

# Compile wallpaper_fix daemon
echo "Compiling wallpaper fix daemon..."
swiftc -o "$SCRIPT_DIR/build/wallpaper_fix" "$SCRIPT_DIR/src/wallpaper_fix.swift" 2>/dev/null || {
    mkdir -p "$SCRIPT_DIR/build"
    swiftc -o "$SCRIPT_DIR/build/wallpaper_fix" "$SCRIPT_DIR/src/wallpaper_fix.swift"
}

# Compile convert_wallpaper tool
echo "Compiling video converter..."
swiftc -o "$SCRIPT_DIR/build/convert_wallpaper" "$SCRIPT_DIR/src/convert_wallpaper.swift" \
    -framework AVFoundation -framework CoreMedia -framework VideoToolbox 2>/dev/null || {
    mkdir -p "$SCRIPT_DIR/build"
    swiftc -o "$SCRIPT_DIR/build/convert_wallpaper" "$SCRIPT_DIR/src/convert_wallpaper.swift" \
        -framework AVFoundation -framework CoreMedia -framework VideoToolbox
}

# Install binaries
mkdir -p "$BIN_DIR"
cp "$SCRIPT_DIR/build/wallpaper_fix" "$BIN_DIR/wallpaper_fix"
cp "$SCRIPT_DIR/build/convert_wallpaper" "$BIN_DIR/convert_wallpaper"
chmod +x "$BIN_DIR/wallpaper_fix" "$BIN_DIR/convert_wallpaper"
echo "Installed binaries to $BIN_DIR"

# Unload existing agent if running
launchctl unload "$LAUNCH_AGENTS/$PLIST_NAME" 2>/dev/null || true

# Install launch agent
mkdir -p "$LAUNCH_AGENTS"
cat > "$LAUNCH_AGENTS/$PLIST_NAME" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.user.wallpaper-fix</string>
    <key>ProgramArguments</key>
    <array>
        <string>$BIN_DIR/wallpaper_fix</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
</dict>
</plist>
EOF

launchctl load "$LAUNCH_AGENTS/$PLIST_NAME"
echo "Launch agent installed and started."

echo ""
echo "=== Installation complete ==="
echo ""
echo "Usage:"
echo "  1. Convert your videos:"
echo "     convert_wallpaper input.mov output.mov"
echo ""
echo "  2. If a video shows a black screen, normalize timestamps first:"
echo "     ffmpeg -i input.mov -an -c:v libx264 -crf 16 -vsync cfr -r 30 \\"
echo "       -video_track_timescale 30000 normalized.mov"
echo "     convert_wallpaper normalized.mov output.mov"
echo ""
echo "  3. Register wallpapers:"
echo "     python3 $(dirname "$0")/src/register_wallpapers.py add output.mov"
echo ""
echo "  4. Open System Settings > Wallpaper and select from 'Custom Videos'"
