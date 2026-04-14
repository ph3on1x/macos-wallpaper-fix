import Foundation

// Fixes a macOS bug where custom aerial wallpapers freeze after the first
// lock/unlock cycle due to a state machine bug in VideoPlayer.
//
// On LOCK: SIGKILL WallpaperAgent. launchd respawns it immediately.
// The fresh instance re-reads Index.plist and rebuilds all wallpaper contexts
// (both lock screen and desktop) from scratch — no stale XPC connections.
// All happens during the lock animation — hidden from the user.

let center = CFNotificationCenterGetDistributedCenter()

let lockCallback: CFNotificationCallback = { _, _, _, _, _ in
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
    task.arguments = ["-9", "WallpaperAgent"]
    try? task.run()
    task.waitUntilExit()
}

CFNotificationCenterAddObserver(
    center, nil, lockCallback,
    "com.apple.screenIsLocked" as CFString,
    nil, .deliverImmediately
)

RunLoop.current.run()
