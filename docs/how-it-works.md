# How Louder works

macOS has no built-in way to go past 100% system volume. Louder gets there without a driver.

## Signal path

1. Louder creates a Core Audio **process tap** (an API available since macOS 14.2; Louder requires macOS 15) of the apps that play to the output device you chose. It captures their sound before macOS routes it to the device. A tap on the output device itself would capture nothing when that device hands its audio to another one, as AirPods Max do when connected by USB-C.
2. Louder looks for newly playing apps every half second and re-checks the apps it holds every tenth of a second. An app joins the tap when it plays only to Louder's device, stays while it is paused, and is let go when it plays to any other device or quits. An app that already plays to another device, or to several at once, is never muted; one that switches devices while Louder holds it is let go at the next check, within about a tenth of a second.
3. The tap starts unmuted. Once it delivers real sound, Louder mutes the original audio (see the mute gate below).
4. Louder applies the boost and plays the result on the device's stereo pair (the speakers set in Audio MIDI Setup; a mono device gets both channels mixed) through a private aggregate device, fading in over 0.15 s.

There is no kernel extension and no virtual audio driver. Nothing leaves your Mac.

## Headphones or speakers

Each output device gets a safety profile. Louder decides which one from the device name and its connection type, in this order:

1. Every Bluetooth device is **Headphones**, whatever its name.
2. A name containing headphone, AirPods, buds, headset or earphone means **Headphones**.
3. The built-in output is **Speakers** only when its current source is the internal speakers, and **Headphones** otherwise.
4. HDMI, DisplayPort and AirPlay outputs are **Speakers**.
5. Anything else (USB and other wired devices) is **Speakers** if its name contains speaker or display, and **Headphones** otherwise.

When in doubt Louder picks Headphones, the more conservative profile. The panel shows which profile is in use. If you pinned a device in the Output picker and it is not connected, Louder does not start and says so; it never boosts a different device than the one you picked.

| Profile | Maximum boost | Loudness ceiling | Peak ceiling |
| --- | --- | --- | --- |
| Headphones | +6 dB | -14 dBFS RMS | -1 dBFS |
| Speakers | +12 dB | -10 dBFS RMS | -1 dBFS |

## Safety

| Protection | Behavior |
| --- | --- |
| Cap | The boost never goes past the profile's maximum, whatever the slider asks for. |
| Loudness guard | Louder measures the short-term RMS level of the incoming audio and lowers the boost so that level plus the boost stays under the profile's loudness ceiling. Quiet content gets the full boost; already-loud content gets little or none. |
| Peak limiter | A stereo-linked limiter, followed by a hard clamp, keeps every output sample at or below -1 dBFS. |
| Ramping | Boost rises at most 3 dB/s, drops instantly when audio gets louder (a 5 ms level detector), holds during silence, and starts from 0 dB every time Louder starts or restarts. |
| Feedback detector | If the measured input level stays above -4 dBFS for 0.3 s, Louder silences its output and turns itself off. |
| Mute gate | The original audio is muted only while the tap delivers real sound (any non-zero sample). Louder's own output starts 0.2 s after muting, and pauses for 0.2 s whenever another app joins, so the boosted copy only plays once Core Audio has settled the mute. After 1 s of pure digital silence Louder stops its output, then hands playback back to macOS, and takes over again when sound returns. A tap that captures nothing, because the permission is missing or the audio takes a route the tap can't see, never silences the Mac. |
| Self-exclusion | Louder never adds its own process to the tap, so it never captures its own output. If it cannot identify its own process, it refuses to start. |
| Fail open | Louder tears everything down, so normal audio returns immediately, and then starts again after a short pause when the boosted device disconnects or disappears, the default output changes (when following the system output), the device's sample rate, output source, channel layout or stereo pair changes, or audio stops flowing for about 1.5 s while an app it holds is playing (5 s while that audio is first starting up). While nothing plays, the device idles, so Louder doesn't keep your Mac awake. After more than 5 restarts in 30 seconds it stays off. |
| Crash safety | The tap uses Core Audio's *muted when tapped* mode: the original audio is muted only while a client is actively reading the tap. If Louder's process dies or is force-quit, nothing reads the tap and normal audio returns. The tap and aggregate device are private to the process. |
| One session | A per-user lock file means only one Louder (app or `louder-cli`) can boost at a time, so two copies can never tap and boost each other. |
| Real-time safety | The audio callback never allocates or locks; it is run once before audio starts so Swift's lazy runtime lookups don't happen on the real-time thread. Louder writes only to the device's stereo pair and writes silence to any other output channels. |

## Permission

Process taps need the System Audio Recording permission. Louder checks it before creating the tap: if it was denied, Louder stays off and shows **Needs permission**; if macOS has not asked yet, it asks. While running it checks again every couple of seconds and turns off if the permission is removed. A tap without the permission receives only silence, so the mute gate never engages and audio plays at its normal volume.

## Signing

Builds are ad-hoc signed (no Developer ID), so macOS may ask for the permission again after an update.
