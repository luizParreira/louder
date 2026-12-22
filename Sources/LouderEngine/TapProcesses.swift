import CoreAudio

struct ProcessOutput: Equatable, Sendable {
    let process: AudioObjectID
    /// Output devices the process is playing to right now; empty while it is silent or paused.
    let devices: [AudioObjectID]
}

/// Chooses which apps Louder takes over: only those playing to Louder's device and nowhere else,
/// so audio meant for another device is never muted there and moved.
enum TapProcesses {
    /// An app joins when it plays only to `device`, stays while it plays nowhere (paused), and
    /// leaves once it plays to any other device or quits.
    static func select(current: [AudioObjectID], outputs: [ProcessOutput], device: AudioObjectID,
                       excluding own: AudioObjectID) -> [AudioObjectID] {
        outputs.compactMap { output -> AudioObjectID? in
            guard output.process != own else { return nil }
            if output.devices.isEmpty { return current.contains(output.process) ? output.process : nil }
            return output.devices.allSatisfy { $0 == device } ? output.process : nil
        }.sorted()
    }
}
