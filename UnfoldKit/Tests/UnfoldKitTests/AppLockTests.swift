import Foundation
import Testing
@testable import UnfoldKit

private final class FakeAuthenticator: Authenticator {
    var available = true
    var result: AuthenticationResult = .success
    var attempts = 0

    func isAvailable() -> Bool { available }

    func authenticate(reason: String) async -> AuthenticationResult {
        attempts += 1
        return result
    }
}

private func makeLock(
    enabled: Bool = false,
    offerSeen: Bool = false,
    authenticator: FakeAuthenticator = FakeAuthenticator()
) -> (AppLock, FakeAuthenticator) {
    let defaults = UserDefaults(suiteName: "AppLockTests-\(UUID().uuidString)")!
    defaults.set(enabled, forKey: AppLock.enabledKey)
    defaults.set(offerSeen, forKey: AppLock.offerSeenKey)
    return (AppLock(authenticator: authenticator, defaults: defaults), authenticator)
}

@Suite("Face ID lock")
struct AppLockTests {
    @Test("The lock is off until the person accepts it")
    func offByDefault() {
        let (lock, _) = makeLock()
        #expect(!lock.isEnabled)
        #expect(!lock.isLocked)
        lock.sceneChanged(to: .background)
        #expect(!lock.isCovered)
    }

    @Test("A launch with the lock on starts covered")
    func startsLocked() {
        let (lock, _) = makeLock(enabled: true)
        #expect(lock.isLocked)
        #expect(lock.isCovered)
    }

    @Test("Going to the background locks, and the journal stays covered meanwhile")
    func locksInBackground() async {
        let (lock, _) = makeLock()
        await lock.enable()
        #expect(!lock.isCovered)
        lock.sceneChanged(to: .inactive)
        #expect(lock.isCovered, "the app switcher snapshot must not show entries")
        lock.sceneChanged(to: .active)
        #expect(!lock.isCovered, "a glance at Control Center doesn't lock")
        lock.sceneChanged(to: .background)
        lock.sceneChanged(to: .active)
        #expect(lock.isLocked)
    }

    @Test("Returning from the background asks for Face ID once")
    func promptsOnReturn() async {
        let (lock, fake) = makeLock()
        await lock.enable()
        fake.attempts = 0
        lock.sceneChanged(to: .background)
        lock.sceneChanged(to: .active)
        await lock.automaticUnlock?.value
        #expect(fake.attempts == 1)
        #expect(!lock.isLocked)
    }

    @Test("Cancelling the prompt stays locked and doesn't ask again by itself")
    func cancelDoesNotLoop() async {
        let (lock, fake) = makeLock(enabled: true)
        fake.result = .cancelled
        lock.sceneChanged(to: .active)
        await lock.automaticUnlock?.value
        // iOS makes the app inactive and active again around its own prompt.
        lock.sceneChanged(to: .inactive)
        lock.sceneChanged(to: .active)
        await lock.automaticUnlock?.value
        #expect(fake.attempts == 1)
        #expect(lock.isLocked)
        #expect(lock.message == nil)
    }

    @Test("A face or passcode that doesn't match stays locked with a calm note")
    func failedAttempt() async {
        let (lock, fake) = makeLock(enabled: true)
        fake.result = .failed
        await lock.unlock()
        #expect(lock.isLocked)
        #expect(lock.message != nil)
        fake.result = .success
        await lock.unlock()
        #expect(!lock.isLocked)
        #expect(lock.message == nil)
    }

    @Test("If the iPhone can no longer check, the journal opens instead of trapping the person")
    func neverTrapped() async {
        let (lock, fake) = makeLock(enabled: true)
        fake.available = false
        await lock.unlock()
        #expect(!lock.isLocked)
        lock.sceneChanged(to: .background)
        #expect(!lock.isLocked)
    }

    @Test("Turning it on needs one successful check")
    func enableNeedsProof() async {
        let (lock, fake) = makeLock()
        fake.result = .cancelled
        #expect(await lock.enable() == false)
        #expect(!lock.isEnabled)
        fake.result = .success
        #expect(await lock.enable())
        #expect(lock.isEnabled)
    }

    @Test("It can't be turned on when the iPhone has no passcode")
    func enableUnavailable() async {
        let (lock, fake) = makeLock()
        fake.available = false
        #expect(await lock.enable() == false)
        #expect(fake.attempts == 0)
    }

    @Test("Turning it off unlocks and is remembered")
    func disableIsRemembered() async {
        let defaults = UserDefaults(suiteName: "AppLockTests-\(UUID().uuidString)")!
        let lock = AppLock(authenticator: FakeAuthenticator(), defaults: defaults)
        await lock.enable()
        lock.disable()
        #expect(!lock.isCovered)
        #expect(!AppLock(authenticator: FakeAuthenticator(), defaults: defaults).isEnabled)
    }

    @Test("The choice survives a relaunch")
    func enabledIsRemembered() async {
        let defaults = UserDefaults(suiteName: "AppLockTests-\(UUID().uuidString)")!
        await AppLock(authenticator: FakeAuthenticator(), defaults: defaults).enable()
        #expect(AppLock(authenticator: FakeAuthenticator(), defaults: defaults).isEnabled)
    }

    @Test("The offer appears once, and only when the iPhone can do it")
    func offerOnce() {
        let (lock, fake) = makeLock()
        fake.available = false
        lock.offerIfNeeded()
        #expect(!lock.isOfferShowing)

        fake.available = true
        lock.offerIfNeeded()
        #expect(lock.isOfferShowing)
        lock.declineOffer()
        lock.offerIfNeeded()
        #expect(!lock.isOfferShowing)
        #expect(!lock.isEnabled)
    }

    @Test("Accepting the offer turns the lock on")
    func acceptOffer() async {
        let (lock, _) = makeLock()
        lock.offerIfNeeded()
        await lock.acceptOffer()
        #expect(lock.isEnabled)
        #expect(!lock.isOfferShowing)
    }
}
