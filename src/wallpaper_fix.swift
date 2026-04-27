import Foundation

// Fixes a macOS bug where custom aerial wallpapers freeze after the first
// lock/unlock cycle due to a state machine bug in VideoPlayer.
//
// On LOCK: SIGTERM WallpaperAerialsExtension. The extension owns the AVPlayer
// and the buggy state machine; killing the parent WallpaperAgent doesn't
// reliably reset it (the extension is hosted under extensionkitservice and
// can survive agent respawn). SIGTERM lets it flush IOSurface/Metal handles
// before exit; the OS respawns it on next demand. Hidden by the lock animation.

let center = CFNotificationCenterGetDistributedCenter()

let lockCallback: CFNotificationCallback = { _, _, _, _, _ in
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
    task.arguments = ["WallpaperAerialsExtension"]
    try? task.run()
    task.waitUntilExit()
}

CFNotificationCenterAddObserver(
    center, nil, lockCallback,
    "com.apple.screenIsLocked" as CFString,
    nil, .deliverImmediately
)

RunLoop.current.run()
