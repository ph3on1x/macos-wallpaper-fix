import Foundation

// Restarts WallpaperAerialsExtension when the screen locks.
// This forces the aerial extension to reinitialize, fixing a macOS bug where
// custom aerial wallpapers freeze after the first unlock.
//
// The restart is triggered on LOCK (not unlock), so the brief reinitialization
// is hidden by the lock animation — no visible flicker.

let center = CFNotificationCenterGetDistributedCenter()

let callback: CFNotificationCallback = { _, _, _, _, _ in
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
    task.arguments = ["WallpaperAerialsExtension"]
    try? task.run()
    task.waitUntilExit()
}

CFNotificationCenterAddObserver(
    center,
    nil,
    callback,
    "com.apple.screenIsLocked" as CFString,
    nil,
    .deliverImmediately
)

RunLoop.current.run()
