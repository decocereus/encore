import AppKit

/// Keeps paused music paused while the Mac is locked, asleep or switched to another user, and for a few seconds after
/// it comes back. Waking the Mac can start playback the user never asked for: headphones reconnect and send Play, or
/// WebKit resumes media it paused for the lock. Music that was playing when the Mac went away is left alone.
@MainActor
final class UnlockGuard {
    private let player: PlayerController
    private var locked = false
    private var asleep = false
    private var screensAsleep = false
    private var switchedOut = false
    private var away = false
    private var release: DispatchWorkItem?

    /// How long after the user returns a play that didn't come from Encore's own controls is still undone.
    private static let grace: TimeInterval = 6

    private static let screenLocked = Notification.Name("com.apple.screenIsLocked")
    private static let screenUnlocked = Notification.Name("com.apple.screenIsUnlocked")

    init(player: PlayerController) {
        self.player = player
        observe(DistributedNotificationCenter.default(), [Self.screenLocked, Self.screenUnlocked])
        observe(NSWorkspace.shared.notificationCenter, [
            NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification,
        ])
    }

    private func observe(_ center: NotificationCenter, _ names: [Notification.Name]) {
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.handle(name) }
            }
        }
    }

    private func handle(_ name: Notification.Name) {
        switch name {
        case Self.screenLocked: locked = true
        case Self.screenUnlocked: locked = false
        case NSWorkspace.willSleepNotification: asleep = true
        case NSWorkspace.didWakeNotification: asleep = false
        case NSWorkspace.screensDidSleepNotification: screensAsleep = true
        case NSWorkspace.screensDidWakeNotification: screensAsleep = false
        case NSWorkspace.sessionDidResignActiveNotification: switchedOut = true
        case NSWorkspace.sessionDidBecomeActiveNotification: switchedOut = false
        default: return
        }
        update()
    }

    private func update() {
        // The display wakes to the lock screen before the user unlocks, so every flag has to clear.
        if locked || asleep || screensAsleep || switchedOut {
            release?.cancel()
            release = nil
            guard !away else { return }
            away = true
            if !player.state.playing { player.holdPause(true) }
        } else if away {
            away = false
            guard player.isHoldingPause else { return }
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    self?.release = nil
                    self?.player.holdPause(false)
                }
            }
            release = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.grace, execute: work)
        }
    }
}
