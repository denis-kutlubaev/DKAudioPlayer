import AVFoundation
import Foundation
import Observation

@MainActor public protocol DKAudioEngine: AnyObject {
    var duration: TimeInterval { get }
    var currentTime: TimeInterval { get set }
    var isPlaying: Bool { get }
    func play() -> Bool
    func pause()
    func stop()
}
extension AVAudioPlayer: DKAudioEngine {}

public enum DKPlaybackState: Equatable, Sendable { case empty, ready, playing, paused, finished, failed(String) }

/// UI-independent successor to DKAudioPlayerViewModel. One controller owns one
/// source, and survives view replacement, folding and presentation changes.
@available(iOS 17.0, *)
@MainActor @Observable
public final class DKPlaybackController {
    public private(set) var state: DKPlaybackState = .empty
    public private(set) var duration: TimeInterval = 0
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var source: URL?
    public var isPlaying: Bool { state == .playing }
    private let managesAudioSession: Bool
    private let makeEngine: (URL) throws -> any DKAudioEngine
    private var engine: (any DKAudioEngine)?
    private var ticker: Task<Void, Never>?
    private var activation: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var resumeAfterInterruption = false

    public init(managesAudioSession: Bool = true, makeEngine: @escaping (URL) throws -> any DKAudioEngine = { try AVAudioPlayer(contentsOf: $0) }) {
        self.managesAudioSession = managesAudioSession
        self.makeEngine = makeEngine
        #if os(iOS)
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let began = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            let resume = ((notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0) & AVAudioSession.InterruptionOptions.shouldResume.rawValue != 0
            Task { @MainActor [weak self] in self?.interruption(began: began, shouldResume: resume) }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            let disconnected = (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
            if disconnected { Task { @MainActor [weak self] in self?.pause() } }
        })
        #endif
    }
    isolated deinit {
        activation?.cancel(); ticker?.cancel(); engine?.stop()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }
    public func load(_ url: URL?) throws {
        activation?.cancel(); activation = nil
        stopTicker(); engine?.stop(); engine = nil
        source = nil; currentTime = 0; duration = 0; state = .empty; resumeAfterInterruption = false
        guard let url else { return }
        do {
            let newEngine = try makeEngine(url)
            guard newEngine.duration.isFinite, newEngine.duration > 0 else { throw PlaybackFailure.invalidAudio }
            engine = newEngine; source = url; duration = newEngine.duration; state = .ready
        } catch { state = .failed(error.localizedDescription); throw error }
    }
    public func play() {
        guard engine != nil, !isPlaying, activation == nil else { return }
        if !managesAudioSession { beginPlayback(); return }
        #if os(iOS)
        activation = Task { [weak self] in
            do {
                if #available(iOS 27.0, *) {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playback, mode: .default)
                    guard try await session.activate(options: []) else { throw PlaybackFailure.cannotPlay }
                } else {
                    try await Task.detached {
                        let session = AVAudioSession.sharedInstance()
                        try session.setCategory(.playback, mode: .default)
                        try session.setActive(true)
                    }.value
                }
                guard !Task.isCancelled else { return }
                self?.activation = nil; self?.beginPlayback()
            } catch {
                guard !Task.isCancelled else { return }
                self?.activation = nil; self?.state = .failed(error.localizedDescription)
            }
        }
        #else
        beginPlayback()
        #endif
    }
    private func beginPlayback() {
        guard let engine else { return }
        do {
            if state == .finished || currentTime >= duration { engine.currentTime = 0; currentTime = 0 }
            guard engine.play() else { throw PlaybackFailure.cannotPlay }
            state = .playing
            stopTicker()
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                    guard let self else { return }
                    self.update()
                }
            }
        } catch { state = .failed(error.localizedDescription); stopTicker() }
    }
    public func pause() {
        activation?.cancel(); activation = nil
        resumeAfterInterruption = false
        engine?.pause(); stopTicker()
        if let engine { currentTime = engine.currentTime; state = .paused }
    }
    public func toggle() { isPlaying ? pause() : play() }
    public func seek(to seconds: TimeInterval) {
        guard seconds.isFinite, let engine else { return }
        let value = min(max(0, seconds), duration)
        engine.currentTime = value; currentTime = value
        if state == .finished { state = .paused }
    }
    public func interruption(began: Bool, shouldResume: Bool) {
        if began {
            let wasPlaying = isPlaying; pause(); resumeAfterInterruption = wasPlaying
        } else {
            let resume = resumeAfterInterruption && shouldResume
            resumeAfterInterruption = false
            if resume { play() }
        }
    }
    public func update() {
        guard let engine else { return }
        currentTime = min(max(engine.currentTime, 0), duration)
        if state == .playing && !engine.isPlaying {
            currentTime = duration; state = .finished; stopTicker()
        }
    }
    private func stopTicker() { ticker?.cancel(); ticker = nil }
    private enum PlaybackFailure: LocalizedError {
        case invalidAudio, cannotPlay
        var errorDescription: String? { self == .invalidAudio ? "Invalid audio file." : "Unable to start playback." }
    }
}
