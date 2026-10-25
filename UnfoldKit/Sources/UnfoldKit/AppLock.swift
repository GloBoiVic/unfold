import Foundation
import LocalAuthentication
import Observation

/// What the lock needs from the device: can it check who is holding the
/// iPhone, and did that check succeed. A fake stands in for this in tests.
protocol Authenticator {
    /// False when no Face ID or passcode is set up on this iPhone.
    func isAvailable() -> Bool
    func authenticate(reason: String) async -> AuthenticationResult
}

enum AuthenticationResult: Equatable {
    case success
    /// The person backed out, or iOS closed the prompt (for example the app went to the background).
    case cancelled
    /// The face or passcode didn't match.
    case failed
    /// The device can't check right now (no passcode, for example).
    case unavailable
}

/// Face ID, with the device passcode as the fallback. All of it stays inside iOS:
/// Unfold never sees a face or a passcode.
struct DeviceAuthenticator: Authenticator {
    func isAvailable() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func authenticate(reason: String) async -> AuthenticationResult {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return .unavailable
        }
        do {
            let ok = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            return ok ? .success : .failed
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .systemCancel, .appCancel: return .cancelled
            case .authenticationFailed: return .failed
            default: return .unavailable
            }
        } catch {
            return .unavailable
        }
    }
}

/// What the app tells the lock about the screen.
public enum LockSceneEvent: Sendable {
    case active, inactive, background
}

/// Face ID lock for the whole journal. Off until the person accepts it.
///
/// While on, the journal is covered whenever it is locked or not on screen
/// (so the app switcher snapshot shows the cover, not entries). It locks when the
/// app goes to the background. The cover is only a cover: the screens underneath
/// stay alive, so a recording in progress is never touched.
@Observable
public final class AppLock {
    public static let enabledKey = "faceIDLockEnabled"
    public static let offerSeenKey = "faceIDLockOfferSeen"

    public private(set) var isEnabled: Bool
    public private(set) var isLocked: Bool
    public private(set) var isAuthenticating = false
    /// A calm line for the lock screen after a try that didn't work.
    public private(set) var message: String?
    /// True when the first-open offer should be on screen.
    public var isOfferShowing = false

    private var sceneIsActive = true
    private var promptOnNextActive: Bool
    private(set) var automaticUnlock: Task<Void, Never>?

    private let authenticator: any Authenticator
    private let defaults: UserDefaults

    /// Reason shown by iOS in the Face ID prompt.
    static let reason = "Unlock your journal."

    public convenience init(defaults: UserDefaults = .standard) {
        self.init(authenticator: DeviceAuthenticator(), defaults: defaults)
    }

    init(authenticator: any Authenticator, defaults: UserDefaults) {
        self.authenticator = authenticator
        self.defaults = defaults
        let enabled = defaults.bool(forKey: Self.enabledKey)
        isEnabled = enabled
        // A fresh launch starts locked, so the first frame never shows entries.
        isLocked = enabled
        promptOnNextActive = enabled
    }

    /// Whether Face ID or a passcode is set up on this iPhone.
    public var isAvailable: Bool { authenticator.isAvailable() }

    /// The journal should be hidden: locked, or not currently on screen.
    public var isCovered: Bool { isEnabled && (isLocked || !sceneIsActive) }

    // MARK: Screen events

    public func sceneChanged(to event: LockSceneEvent) {
        switch event {
        case .active:
            sceneIsActive = true
            if isLocked, promptOnNextActive, !isAuthenticating {
                promptOnNextActive = false
                automaticUnlock = Task { await unlock() }
            }
        case .inactive:
            sceneIsActive = false
        case .background:
            sceneIsActive = false
            if isEnabled, isAvailable {
                isLocked = true
                // Face ID's own prompt only makes the app inactive. Only a real
                // trip to the background asks for a new prompt on return.
                promptOnNextActive = true
            }
        }
    }

    // MARK: Unlocking

    /// Asks iOS to check the person. If the iPhone can no longer check
    /// (the passcode was removed), the journal opens: nobody is locked out.
    public func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        message = nil
        guard isAvailable else {
            isLocked = false
            return
        }
        isAuthenticating = true
        let result = await authenticator.authenticate(reason: Self.reason)
        isAuthenticating = false
        switch result {
        case .success, .unavailable:
            isLocked = false
        case .failed:
            message = "That didn't work. Try again when you're ready."
        case .cancelled:
            break
        }
    }

    // MARK: Turning it on and off

    /// Turns the lock on after one successful check, so it can't lock someone out
    /// on the first try. Returns whether it is now on.
    @discardableResult
    public func enable() async -> Bool {
        guard isAvailable, !isAuthenticating else { return false }
        isAuthenticating = true
        let result = await authenticator.authenticate(reason: "Turn on the lock for your journal.")
        isAuthenticating = false
        guard result == .success else { return false }
        isEnabled = true
        isLocked = false
        defaults.set(true, forKey: Self.enabledKey)
        return true
    }

    public func disable() {
        isEnabled = false
        isLocked = false
        message = nil
        defaults.set(false, forKey: Self.enabledKey)
    }

    // MARK: First-open offer

    /// Shows the offer once, the first time Unfold opens, if the iPhone can do it.
    /// If it can't, the offer waits; the shield screen explains why.
    public func offerIfNeeded() {
        guard !defaults.bool(forKey: Self.offerSeenKey), !isEnabled, isAvailable else { return }
        defaults.set(true, forKey: Self.offerSeenKey)
        isOfferShowing = true
    }

    public func acceptOffer() async {
        await enable()
        isOfferShowing = false
    }

    public func declineOffer() {
        isOfferShowing = false
    }
}
