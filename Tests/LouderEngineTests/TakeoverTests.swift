import CoreAudio
import Foundation
import Testing
@testable import LouderEngine

// MARK: Mute gate

/// Feeds the gate one tick every 0.1 s and returns every action with its time.
private func drive(_ gate: inout MuteGate, from start: Double, to end: Double, signal: (Double) -> Bool) -> [(Double, MuteGate.Action)] {
    var actions: [(Double, MuteGate.Action)] = []
    var t = start
    while t <= end + 1e-9 {
        for action in gate.update(signal: signal(t), now: t) { actions.append((t, action)) }
        t += 0.1
    }
    return actions
}

@Test func gateNeverEngagesWithoutSound() {
    var gate = MuteGate()
    #expect(drive(&gate, from: 0, to: 60, signal: { _ in false }).isEmpty)
    #expect(!gate.isEngaged)
    #expect(!gate.isOutputEnabled)
}

@Test func gateMutesFirstAndStartsOutputOnlyAfterMutingSettles() {
    var gate = MuteGate()
    #expect(gate.update(signal: false, now: 0).isEmpty)
    #expect(gate.update(signal: true, now: 0.1) == [.muteOriginal])
    #expect(gate.isEngaged)
    #expect(!gate.isOutputEnabled)
    #expect(gate.update(signal: true, now: 0.2).isEmpty)
    #expect(gate.update(signal: true, now: 0.3).isEmpty)
    #expect(gate.update(signal: true, now: 0.3 + 1e-6) == [.enableOutput])
    #expect(gate.isOutputEnabled)
    #expect(gate.update(signal: true, now: 0.4).isEmpty)
}

@Test func gateStopsOutputBeforeUnmuting() {
    var gate = MuteGate()
    let actions = drive(&gate, from: 0, to: 10) { $0 < 3 }
    #expect(actions.map(\.1) == [.muteOriginal, .enableOutput, .disableOutput, .unmuteOriginal])
    let released = actions.filter { $0.1 == .unmuteOriginal }.map(\.0)
    #expect(released.count == 1)
    #expect(released[0] >= 3.9 && released[0] <= 4.05)
    #expect(!gate.isEngaged)
}

@Test func gateHoldsThroughShortGaps() {
    var gate = MuteGate()
    let actions = drive(&gate, from: 0, to: 10) { t in t < 2 || (t > 2.8 && t < 5) }
    #expect(actions.map(\.1) == [.muteOriginal, .enableOutput, .disableOutput, .unmuteOriginal])
}

@Test func gateReleasesWithoutStartingOutputWhenSoundStopsWhileSettling() {
    var gate = MuteGate()
    #expect(gate.update(signal: true, now: 0) == [.muteOriginal])
    #expect(gate.update(signal: false, now: 0.15).isEmpty)
    #expect(gate.update(signal: false, now: 1.0) == [.unmuteOriginal])
    #expect(!gate.isEngaged)
    #expect(gate.update(signal: true, now: 2) == [.muteOriginal])
}

@Test func everyMuteIsFollowedByAnUnmuteOnceSoundStops() {
    var gate = MuteGate()
    var muted = false
    var outputOn = false
    for step in 0..<2000 {
        let t = Double(step) * 0.1
        let sound = (step / 7) % 3 != 0 && t < 150
        for action in gate.update(signal: sound, now: t) {
            switch action {
            case .muteOriginal: #expect(!muted); muted = true
            case .enableOutput: #expect(muted && !outputOn); outputOn = true
            case .disableOutput: #expect(outputOn); outputOn = false
            case .unmuteOriginal: #expect(muted && !outputOn); muted = false
            }
        }
        #expect(!outputOn || muted)
    }
    #expect(!muted && !outputOn)
}

@Test func resetReleasesTheGate() {
    var gate = MuteGate()
    _ = drive(&gate, from: 0, to: 1) { _ in true }
    #expect(gate.isOutputEnabled)
    gate.reset()
    #expect(!gate.isEngaged)
    #expect(!gate.isOutputEnabled)
    #expect(gate.update(signal: false, now: 5).isEmpty)
}

// MARK: Which apps Louder takes over

private let louderDevice: AudioObjectID = 10
private let otherDevice: AudioObjectID = 20
private let own: AudioObjectID = 99

@Test func onlyAppsPlayingSolelyToLouderDeviceAreTapped() {
    let outputs = [
        ProcessOutput(process: 1, devices: [louderDevice]),
        ProcessOutput(process: 2, devices: [otherDevice]),
        ProcessOutput(process: 3, devices: [louderDevice, otherDevice]),
        ProcessOutput(process: 4, devices: []),
        ProcessOutput(process: own, devices: [louderDevice]),
    ]
    #expect(TapProcesses.select(current: [], outputs: outputs, device: louderDevice, excluding: own) == [1])
}

@Test func pausedAppsStayTappedUntilTheyPlayElsewhereOrQuit() {
    var current = TapProcesses.select(current: [], outputs: [ProcessOutput(process: 1, devices: [louderDevice])], device: louderDevice, excluding: own)
    #expect(current == [1])
    current = TapProcesses.select(current: current, outputs: [ProcessOutput(process: 1, devices: [])], device: louderDevice, excluding: own)
    #expect(current == [1])
    current = TapProcesses.select(current: current, outputs: [ProcessOutput(process: 1, devices: [otherDevice])], device: louderDevice, excluding: own)
    #expect(current.isEmpty)
    current = TapProcesses.select(current: [1], outputs: [], device: louderDevice, excluding: own)
    #expect(current.isEmpty)
}

@Test func louderNeverTapsItself() {
    #expect(TapProcesses.select(current: [own], outputs: [ProcessOutput(process: own, devices: [])], device: louderDevice, excluding: own).isEmpty)
}

@Test func appThatAlsoPlaysElsewhereIsLetGo() {
    let current = TapProcesses.select(current: [1], outputs: [ProcessOutput(process: 1, devices: [louderDevice, otherDevice])], device: louderDevice, excluding: own)
    #expect(current.isEmpty)
}

// MARK: Takeover

private func playing(_ process: AudioObjectID, on device: AudioObjectID = louderDevice) -> ProcessOutput {
    ProcessOutput(process: process, devices: [device])
}

private func paused(_ process: AudioObjectID) -> ProcessOutput {
    ProcessOutput(process: process, devices: [])
}

/// A takeover holding `processes`, with Louder's output already playing.
private func engagedTakeover(_ processes: [AudioObjectID]) -> Takeover {
    var takeover = Takeover(device: louderDevice, own: own, gating: true, outputs: processes.map { playing($0) })
    #expect(takeover.tick(outputs: processes.map { playing($0) }, signal: true, now: 0) == [.muteOriginal])
    #expect(takeover.tick(outputs: processes.map { playing($0) }, signal: true, now: 0.3) == [.enableOutput])
    return takeover
}

@Test func takeoverStartsWithTheAppsAlreadyPlayingToLouderDevice() {
    let takeover = Takeover(device: louderDevice, own: own, gating: true,
                            outputs: [playing(1), playing(2, on: otherDevice), paused(3), playing(own)])
    #expect(takeover.processes == [1])
    #expect(takeover.isPlaying)
    #expect(!takeover.isEngaged)
}

@Test func appMovingElsewhereIsLetGoBeforeAnythingIsMuted() {
    var takeover = Takeover(device: louderDevice, own: own, gating: true, outputs: [playing(1)])
    #expect(takeover.tick(outputs: [paused(1)], signal: false, now: 0).isEmpty)
    #expect(takeover.processes == [1])
    let effects = takeover.tick(outputs: [playing(1, on: otherDevice)], signal: true, now: 0.1)
    #expect(effects == [.setProcesses([])])
    #expect(!takeover.isEngaged)
}

@Test func appMovingElsewhereWhileEngagedIsLetGoWithoutInterruptingOthers() {
    var takeover = engagedTakeover([1, 2])
    let effects = takeover.tick(outputs: [playing(1), playing(2, on: otherDevice)], signal: true, now: 0.4)
    #expect(effects == [.setProcesses([1])])
    #expect(takeover.isOutputEnabled)
}

@Test func joiningAppPausesOutputUntilItsMuteSettles() {
    var takeover = engagedTakeover([1])
    #expect(takeover.tick(outputs: [playing(1), playing(2)], signal: true, now: 0.4) == [.disableOutput, .setProcesses([1, 2])])
    #expect(!takeover.isOutputEnabled)
    #expect(takeover.isEngaged)
    #expect(takeover.tick(outputs: [playing(1), playing(2)], signal: true, now: 0.5).isEmpty)
    #expect(takeover.tick(outputs: [playing(1), playing(2)], signal: true, now: 0.61) == [.enableOutput])
}

@Test func partialChecksNeverAddApps() {
    var takeover = Takeover(device: louderDevice, own: own, gating: true, outputs: [playing(1)])
    #expect(takeover.tick(outputs: [playing(1)], signal: false, now: 0).isEmpty)
    #expect(takeover.processes == [1])
}

@Test func emptyTapNeverMutes() {
    var takeover = Takeover(device: louderDevice, own: own, gating: true, outputs: [])
    for step in 0..<20 {
        #expect(takeover.tick(outputs: [], signal: true, now: Double(step) * 0.1).isEmpty)
    }
    #expect(!takeover.isEngaged)
}

@Test func selfTestModeNeverMutes() {
    var takeover = Takeover(device: louderDevice, own: own, gating: false, outputs: [playing(1)])
    for step in 0..<50 {
        #expect(takeover.tick(outputs: [playing(1)], signal: true, now: Double(step) * 0.1).isEmpty)
    }
    #expect(!takeover.isEngaged)
}

@Test func playingFollowsTheCapturedAppsOnly() {
    var takeover = Takeover(device: louderDevice, own: own, gating: true, outputs: [playing(1)])
    _ = takeover.tick(outputs: [paused(1)], signal: false, now: 0)
    #expect(!takeover.isPlaying)
    _ = takeover.tick(outputs: [paused(1), playing(2, on: otherDevice)], signal: false, now: 0.5)
    #expect(!takeover.isPlaying)
    _ = takeover.tick(outputs: [playing(1)], signal: false, now: 0.6)
    #expect(takeover.isPlaying)
}

@Test func resetSharedStateTurnsOutputOff() {
    let shared = SharedState()
    shared.outputEnabled.store(true, ordering: .relaxed)
    shared.reset()
    let enabled = shared.outputEnabled.load(ordering: .relaxed)
    #expect(!enabled)
}

// MARK: Stereo pair

@Test func stereoPairFollowsTheDevicePreference() {
    #expect(HAL.stereoOutputs(preferred: (1, 2), outputChannels: 2) == (0, 1))
    #expect(HAL.stereoOutputs(preferred: (3, 4), outputChannels: 8) == (2, 3))
    #expect(HAL.stereoOutputs(preferred: (2, 1), outputChannels: 2) == (1, 0))
    #expect(HAL.stereoOutputs(preferred: (1, 1), outputChannels: 2) == (0, 0))
}

@Test func invalidStereoPairFallsBackToTheFirstChannels() {
    #expect(HAL.stereoOutputs(preferred: nil, outputChannels: 2) == (0, 1))
    #expect(HAL.stereoOutputs(preferred: (0, 0), outputChannels: 2) == (0, 1))
    #expect(HAL.stereoOutputs(preferred: (5, 6), outputChannels: 4) == (0, 1))
    #expect(HAL.stereoOutputs(preferred: (1, 2), outputChannels: 1) == (0, 0))
}

// MARK: Render output

private final class Harness {
    let shared = SharedState()
    let context: RenderContext
    let frames = 512
    let tapChannels = 2
    let outputChannels: Int
    let input: UnsafeMutablePointer<Float>
    let output: UnsafeMutablePointer<Float>
    let inputList: UnsafeMutableAudioBufferListPointer
    let outputList: UnsafeMutableAudioBufferListPointer
    var block = 0

    init(outputChannels: Int = 2, stereoOutputs: (left: Int, right: Int) = (0, 1), silentOutput: Bool = false) {
        self.outputChannels = outputChannels
        context = RenderContext(
            processor: BoostProcessor(sampleRate: 48_000, profile: .headphones),
            shared: shared, channels: tapChannels, skipInputChannels: 0, silentOutput: silentOutput,
            sampleRate: 48_000, stereoOutputs: stereoOutputs
        )
        shared.targetBoostDB = 0
        input = .allocate(capacity: frames * tapChannels)
        output = .allocate(capacity: frames * outputChannels)
        input.initialize(repeating: 0, count: frames * tapChannels)
        output.initialize(repeating: 1, count: frames * outputChannels)
        inputList = AudioBufferList.allocate(maximumBuffers: 1)
        inputList[0] = AudioBuffer(mNumberChannels: UInt32(tapChannels), mDataByteSize: UInt32(frames * tapChannels * 4), mData: input)
        outputList = AudioBufferList.allocate(maximumBuffers: 1)
        outputList[0] = AudioBuffer(mNumberChannels: UInt32(outputChannels), mDataByteSize: UInt32(frames * outputChannels * 4), mData: output)
    }

    deinit {
        input.deallocate()
        output.deallocate()
        free(inputList.unsafeMutablePointer)
        free(outputList.unsafeMutablePointer)
    }

    /// Renders one block (left a -20 dBFS 440 Hz sine, right a -26 dBFS 660 Hz sine, or
    /// silence) and returns the output samples.
    @discardableResult
    func render(sound: Bool) -> [Float] {
        for f in 0..<frames {
            let t = Float(block * frames + f) / 48_000
            input[f * 2] = sound ? 0.1 * sinf(2 * .pi * 440 * t) : 0
            input[f * 2 + 1] = sound ? 0.05 * sinf(2 * .pi * 660 * t) : 0
        }
        block += 1
        context.render(UnsafePointer(inputList.unsafePointer), outputList.unsafeMutablePointer)
        return Array(UnsafeBufferPointer(start: output, count: frames * outputChannels))
    }

    func settle() {
        shared.outputEnabled.store(true, ordering: .relaxed)
        for _ in 0..<30 { render(sound: true) }
    }

    func left(_ f: Int) -> Float { input[f * 2] }
    func right(_ f: Int) -> Float { input[f * 2 + 1] }
}

@Test func silentCaptureNeverCountsAsSound() {
    let h = Harness()
    h.shared.outputEnabled.store(true, ordering: .relaxed)
    for _ in 0..<20 {
        #expect(h.render(sound: false).allSatisfy { $0 == 0 })
    }
    #expect(h.shared.signalCycles.load(ordering: .relaxed) == 0)
    #expect(h.shared.dataCycles.load(ordering: .relaxed) == 20)
}

@Test func outputStaysSilentUntilTheGateEngages() {
    let h = Harness()
    for _ in 0..<20 {
        #expect(h.render(sound: true).allSatisfy { $0 == 0 })
    }
    #expect(h.shared.signalCycles.load(ordering: .relaxed) == 20)
}

@Test func outputFadesInAfterEngagingAndStopsAtOnceWhenReleased() {
    let h = Harness()
    h.render(sound: true)
    h.shared.outputEnabled.store(true, ordering: .relaxed)
    let first = h.render(sound: true)
    let firstPeak = first.map(abs).max() ?? 0
    #expect(firstPeak > 0)
    #expect(firstPeak < 0.1 * 0.1)

    for _ in 0..<30 { h.render(sound: true) }
    let settled = h.render(sound: true)
    for f in stride(from: 0, to: h.frames, by: 7) {
        #expect(abs(settled[f * 2] - h.left(f)) < 1e-4)
        #expect(abs(settled[f * 2 + 1] - h.right(f)) < 1e-4)
    }

    h.shared.outputEnabled.store(false, ordering: .relaxed)
    #expect(h.render(sound: true).allSatisfy { $0 == 0 })

    h.shared.outputEnabled.store(true, ordering: .relaxed)
    let again = h.render(sound: true)
    #expect((again.map(abs).max() ?? 1) < 0.1 * 0.1)
}

@Test func silentOutputOptionOverridesTheGate() {
    let h = Harness(silentOutput: true)
    h.shared.outputEnabled.store(true, ordering: .relaxed)
    for _ in 0..<5 {
        #expect(h.render(sound: true).allSatisfy { $0 == 0 })
    }
    #expect(h.shared.signalCycles.load(ordering: .relaxed) == 5)
}

@Test func stereoGoesToThePreferredPairOfAMultichannelDevice() {
    let h = Harness(outputChannels: 4, stereoOutputs: (2, 3))
    h.settle()
    let out = h.render(sound: true)
    for f in stride(from: 0, to: h.frames, by: 5) {
        #expect(out[f * 4] == 0)
        #expect(out[f * 4 + 1] == 0)
        #expect(abs(out[f * 4 + 2] - h.left(f)) < 1e-4)
        #expect(abs(out[f * 4 + 3] - h.right(f)) < 1e-4)
    }
}

@Test func monoDeviceGetsBothChannelsMixed() {
    let h = Harness(outputChannels: 1, stereoOutputs: (0, 0))
    h.settle()
    let out = h.render(sound: true)
    for f in stride(from: 0, to: h.frames, by: 5) {
        #expect(abs(out[f] - (h.left(f) + h.right(f)) / 2) < 1e-4)
    }
}

@Test func singlePreferredChannelGetsBothChannelsMixedAndTheRestStaySilent() {
    let h = Harness(outputChannels: 2, stereoOutputs: (1, 1))
    h.settle()
    let out = h.render(sound: true)
    for f in stride(from: 0, to: h.frames, by: 5) {
        #expect(out[f * 2] == 0)
        #expect(abs(out[f * 2 + 1] - (h.left(f) + h.right(f)) / 2) < 1e-4)
    }
}
