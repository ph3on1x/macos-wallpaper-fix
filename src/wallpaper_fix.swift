import Foundation

// Fixes a macOS bug where custom aerial wallpapers freeze after the first
// lock/unlock cycle due to a state machine bug in VideoPlayer.
//
// On LOCK: kill WallpaperAerialsExtension (hidden by lock animation), then
// post Darwin notifications to nudge WallpaperAgent into properly re-acquiring
// both the lock screen and desktop wallpaper contexts when the extension respawns.
// Nothing happens on unlock — zero visual disruption.

let center = CFNotificationCenterGetDistributedCenter()
let darwinCenter = CFNotificationCenterGetDarwinNotifyCenter()

let lockCallback: CFNotificationCallback = { _, _, _, _, _ in
    // Kill the aerial extension — respawns automatically
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
    task.arguments = ["WallpaperAerialsExtension"]
    try? task.run()
    task.waitUntilExit()

    // After a brief pause for the extension to respawn, post notifications
    // to nudge WallpaperAgent to re-acquire the desktop context
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
        // Try multiple notification channels that WallpaperAgent may listen to
        for name in [
            "com.apple.wallpaper",
            "com.apple.wallpaper.aerialactivity.update",
            "com.apple.desktop",
        ] {
            CFNotificationCenterPostNotification(
                darwinCenter, CFNotificationName(name as CFString),
                nil, nil, true
            )
        }
    }
}

CFNotificationCenterAddObserver(
    center, nil, lockCallback,
    "com.apple.screenIsLocked" as CFString,
    nil, .deliverImmediately
)

RunLoop.current.run()
