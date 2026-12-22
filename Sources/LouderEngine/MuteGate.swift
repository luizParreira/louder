import Foundation

/// Decides when Louder may mute the original audio and play its boosted copy instead.
///
/// Muting is only safe while the tap demonstrably delivers sound. A tap that captures silence
/// (missing permission, or audio routed somewhere the tap can't see) would otherwise silence
/// the Mac. The gate mutes on the first captured signal, starts Louder's output once muting has
/// settled, and after a stretch of pure digital silence stops the output before unmuting.
///
/// Times are seconds on a monotonic clock.
struct MuteGate {
    static let releaseAfterSilence: TimeInterval = 1
    /// Core Audio briefly unmutes while a mute change settles; starting the boosted copy only
    /// afterwards keeps the original and the copy from playing on top of each other.
    static let outputDelay: TimeInterval = 0.2

    enum Action: Equatable {
        case muteOriginal
        case enableOutput
        case disableOutput
        case unmuteOriginal
    }

    private enum Phase: Equatable {
        case released
        case settling(since: TimeInterval)
        case engaged
    }

    private var phase = Phase.released
    private var lastSignal: TimeInterval?

    /// True while the original audio is muted.
    var isEngaged: Bool { phase != .released }
    /// True while Louder's boosted copy may play.
    var isOutputEnabled: Bool { phase == .engaged }

    mutating func update(signal: Bool, now: TimeInterval) -> [Action] {
        if signal { lastSignal = now }
        switch phase {
        case .released:
            guard signal else { return [] }
            phase = .settling(since: now)
            return [.muteOriginal]
        case .settling, .engaged:
            if let lastSignal, now - lastSignal >= Self.releaseAfterSilence {
                let wasPlaying = phase == .engaged
                phase = .released
                return wasPlaying ? [.disableOutput, .unmuteOriginal] : [.unmuteOriginal]
            }
            if case .settling(let since) = phase, now - since >= Self.outputDelay {
                phase = .engaged
                return [.enableOutput]
            }
            return []
        }
    }

    /// Call before another app joins the tap: its mute settles like the first one, so the
    /// boosted copy pauses until it has.
    mutating func resettle(now: TimeInterval) -> [Action] {
        switch phase {
        case .released:
            return []
        case .settling:
            phase = .settling(since: now)
            return []
        case .engaged:
            phase = .settling(since: now)
            return [.disableOutput]
        }
    }

    mutating func reset() {
        self = MuteGate()
    }
}
