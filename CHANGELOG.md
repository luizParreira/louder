# Changelog

All notable changes to Louder are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [1.0.2] - 2026-12-22

### Fixed

- Turning Louder on could silence all audio instead of boosting it. With AirPods Max connected by USB-C, the tap on the output device captured nothing but still muted every app. Louder now captures the apps that play to its device before macOS routes their sound, and mutes the original audio only while it is actually receiving sound, so a capture failure leaves normal audio playing.
- On a device with more than two output channels, Louder played on channels 1 and 2 even when the device's stereo speakers are set to other channels in Audio MIDI Setup. It now uses the device's stereo pair. A mono output now gets both channels mixed instead of only the left one.
- `louder-cli` crashed on Ctrl-C instead of stopping cleanly.

### Changed

- Louder boosts only apps that play to its output device. An app that plays to another device, or to several devices at once, is left alone.
- `louder-cli --selftest --require-signal` fails unless real sound was captured.

### Known issues

- With AirPods Max connected by USB-C, Louder doesn't boost yet. macOS sends their audio through a hidden USB device that Louder doesn't take over, so your audio plays at its normal volume. Over Bluetooth they work.

## [1.0.1] - 2026-11-06

No changes to how the app behaves.

### Fixed

- The project now builds with Swift 6.1 (Xcode 16).

### Changed

- Release builds now come from the GitHub release workflow. CI also builds the release artifacts on every push.

## [1.0.0] - 2026-11-04

Initial release.

### Added

- Menu bar app that boosts system audio past 100%, using Core Audio process taps. Requires macOS 15.
- Per-device boost caps: +6 dB for headphones and unrecognized devices, +12 dB for built-in, HDMI, DisplayPort and AirPlay speakers and other devices named as speakers, displays or TVs.
- Loudness guard, peak limiter (-1 dBFS ceiling), boost ramping (up at most 3 dB/s, always from 0 dB), and a feedback detector that turns Louder off.
- Fail-open teardown and automatic restart when the output device disconnects or changes, its sample rate, source or channel layout changes, or audio stops flowing; Louder stays off after more than 5 restarts in 30 seconds.
- Output picker (follow the system output or pin a device) and launch at login.
- Turns off before sleep and back on after wake, and remembers boost, output and on/off state.
- One-line installer and uninstaller scripts; ad-hoc signed universal builds as DMG and zip.

[1.0.2]: https://github.com/luizParreira/louder/releases/tag/v1.0.2
[1.0.1]: https://github.com/luizParreira/louder/releases/tag/v1.0.1
[1.0.0]: https://github.com/luizParreira/louder/releases/tag/v1.0.0
