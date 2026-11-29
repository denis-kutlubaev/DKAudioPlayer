# DKAudioPlayer

A Swift audio engine for local files, independent of presentation. The root Swift
Package exposes `DKPlaybackController` on iOS 17+ and macOS 14+. It uses AVAudioPlayer
and Observation; clients can build native SwiftUI or UIKit controls around its state.

```swift
@State private var player = DKPlaybackController()

// Configure a local source; a missing/invalid replacement clears the previous one.
try player.load(fileURL)
player.play()
player.pause()
player.seek(to: 12.375)
try player.load(nil)
```

Observe `state`, `source`, `isPlaying`, `currentTime` and `duration`. States include
empty, ready, playing, paused, finished and failed(message). All control is on the
main actor. iOS audio-session activation is asynchronous (iOS 27 API or a background
fallback), and cancelling or replacing a source cancels pending activation. Set
`managesAudioSession: false` when the embedding app owns session activation.

The library handles interruptions, headphone disconnection, bounded fractional
seeking and one cancellable playback clock. The embedding app owns UI, Premium,
selection, download storage, Now Playing metadata and remote-command integration.
Hiding a view does not stop the engine. Releasing it cancels its clock and observers.

Run `swift test` for engine regression tests. An injectable `DKAudioEngine` enables
deterministic tests without audio hardware. The legacy nested package/example is
retained for existing users; the new root package does not compile that presentation.

MIT licensed. Copyright Denis Kutlubaev and contributors; see LICENSE.
