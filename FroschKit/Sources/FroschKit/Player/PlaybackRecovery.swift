import Foundation

public enum PlaybackHealth: String, Sendable, Equatable {
    case idle
    case loading
    case playing
    case paused
    case stalled
    case failed
}

public struct PlaybackRecoveryPolicy: Sendable, Equatable {
    public var maxAutomaticRetries: Int
    public var stallTimeout: TimeInterval
    public var retryDelay: TimeInterval

    public init(maxAutomaticRetries: Int = 3, stallTimeout: TimeInterval = 8, retryDelay: TimeInterval = 1.2) {
        self.maxAutomaticRetries = maxAutomaticRetries
        self.stallTimeout = stallTimeout
        self.retryDelay = retryDelay
    }
}

public struct PlaybackRecoveryState: Sendable, Equatable {
    public var health: PlaybackHealth
    public var retries: Int
    public var showReloadControl: Bool
    public var message: String

    public init(
        health: PlaybackHealth = .idle,
        retries: Int = 0,
        showReloadControl: Bool = false,
        message: String = ""
    ) {
        self.health = health
        self.retries = retries
        self.showReloadControl = showReloadControl
        self.message = message
    }
}

public enum PlaybackRecovery {
    public static func afterFailure(
        state: PlaybackRecoveryState,
        policy: PlaybackRecoveryPolicy,
        reason: String
    ) -> (PlaybackRecoveryState, Bool) {
        var next = state
        next.health = .failed
        next.message = reason
        next.showReloadControl = true
        if state.retries < policy.maxAutomaticRetries {
            next.retries = state.retries + 1
            return (next, true)
        }
        return (next, false)
    }

    public static func afterStall(
        state: PlaybackRecoveryState,
        policy: PlaybackRecoveryPolicy
    ) -> (PlaybackRecoveryState, Bool) {
        var next = state
        next.health = .stalled
        next.message = "Wiedergabe hängt"
        next.showReloadControl = true
        if state.retries < policy.maxAutomaticRetries {
            next.retries = state.retries + 1
            return (next, true)
        }
        return (next, false)
    }

    public static func afterSuccess(_ state: PlaybackRecoveryState) -> PlaybackRecoveryState {
        PlaybackRecoveryState(health: .playing, retries: 0, showReloadControl: false, message: "")
    }
}
