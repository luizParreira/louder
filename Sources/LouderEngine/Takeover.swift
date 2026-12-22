import CoreAudio

/// Decides, once per watchdog tick, which apps Louder captures and when it takes over their
/// audio. The engine carries out the effects in order.
struct Takeover {
    enum Effect: Equatable {
        case setProcesses([AudioObjectID])
        case muteOriginal
        case enableOutput
        case disableOutput
        case unmuteOriginal
    }

    let device: AudioObjectID
    let own: AudioObjectID
    /// False when the original audio must never be muted (self-tests).
    let gating: Bool
    private(set) var processes: [AudioObjectID]
    /// True while a captured app is playing, so audio should be flowing.
    private(set) var isPlaying = false
    private var gate = MuteGate()

    var isEngaged: Bool { gate.isEngaged }
    var isOutputEnabled: Bool { gate.isOutputEnabled }

    init(device: AudioObjectID, own: AudioObjectID, gating: Bool, outputs: [ProcessOutput]) {
        self.device = device
        self.own = own
        self.gating = gating
        processes = TapProcesses.select(current: [], outputs: outputs, device: device, excluding: own)
        isPlaying = Self.anyPlaying(processes, in: outputs)
    }

    /// `outputs` lists every app on a full check, or only the captured ones in between; either
    /// way an app that now plays elsewhere is let go before the gate can mute anything.
    mutating func tick(outputs: [ProcessOutput], signal: Bool, now: TimeInterval) -> [Effect] {
        var effects: [Effect] = []
        let next = TapProcesses.select(current: processes, outputs: outputs, device: device, excluding: own)
        if next != processes {
            if next.contains(where: { !processes.contains($0) }) {
                effects += gate.resettle(now: now).map(Self.effect)
            }
            effects.append(.setProcesses(next))
            processes = next
        }
        isPlaying = Self.anyPlaying(processes, in: outputs)
        if gating {
            effects += gate.update(signal: signal && !processes.isEmpty, now: now).map(Self.effect)
        }
        return effects
    }

    private static func anyPlaying(_ processes: [AudioObjectID], in outputs: [ProcessOutput]) -> Bool {
        outputs.contains { processes.contains($0.process) && !$0.devices.isEmpty }
    }

    private static func effect(_ action: MuteGate.Action) -> Effect {
        switch action {
        case .muteOriginal: .muteOriginal
        case .enableOutput: .enableOutput
        case .disableOutput: .disableOutput
        case .unmuteOriginal: .unmuteOriginal
        }
    }
}
