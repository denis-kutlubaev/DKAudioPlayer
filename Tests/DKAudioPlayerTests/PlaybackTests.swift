import XCTest
@testable import DKAudioPlayer
@MainActor final class PlaybackTests: XCTestCase {
    final class Engine: DKAudioEngine {
        var duration = 50.0
        var currentTime = 0.0
        var isPlaying = false
        var stops = 0
        func play() -> Bool { isPlaying = true; return true }
        func pause() { isPlaying = false }
        func stop() { stops += 1; isPlaying = false }
    }
    func testFractionalSeekAndBounds() throws {
        let engine = Engine(), player = DKPlaybackController(managesAudioSession: false, makeEngine: { _ in engine })
        try player.load(URL(fileURLWithPath: "/sample.mp3"))
        player.seek(to: 4.375); XCTAssertEqual(engine.currentTime, 4.375)
        player.seek(to: -1); XCTAssertEqual(engine.currentTime, 0)
        player.seek(to: 90); XCTAssertEqual(engine.currentTime, 50)
        player.seek(to: .nan); XCTAssertEqual(engine.currentTime, 50)
    }
    func testSourceReplacementAndClear() throws {
        let engine = Engine(), player = DKPlaybackController(managesAudioSession: false, makeEngine: { _ in engine })
        try player.load(URL(fileURLWithPath: "/sample.mp3")); player.seek(to: 7)
        try player.load(nil)
        XCTAssertEqual(engine.stops, 1); XCTAssertEqual(player.state, .empty)
        XCTAssertEqual(player.currentTime, 0); XCTAssertEqual(player.duration, 0)
    }
    func testInvalidSourceLeavesNoPreviousAudio() throws {
        let player = DKPlaybackController(managesAudioSession: false, makeEngine: { _ in throw NSError(domain: "test", code: 1) })
        XCTAssertThrowsError(try player.load(URL(fileURLWithPath: "/missing")))
        XCTAssertNil(player.source); XCTAssertEqual(player.duration, 0)
    }
    func testPauseInterruptionAndCompletion() throws {
        let engine = Engine(), player = DKPlaybackController(managesAudioSession: false, makeEngine: { _ in engine })
        try player.load(URL(fileURLWithPath: "/sample.mp3")); player.play()
        XCTAssertTrue(player.isPlaying)
        player.interruption(began: true, shouldResume: false); XCTAssertEqual(player.state, .paused)
        player.interruption(began: false, shouldResume: true); XCTAssertTrue(player.isPlaying)
        engine.isPlaying = false; player.update(); XCTAssertEqual(player.state, .finished)
        player.play(); XCTAssertEqual(engine.currentTime, 0)
        player.pause(); XCTAssertEqual(player.state, .paused)
    }
}

@MainActor
extension PlaybackTests {
    func testRepeatedPlayAndReleaseDoNotRetainController() throws {
        let engine = Engine()
        var player: DKPlaybackController? = DKPlaybackController(managesAudioSession: false, makeEngine: { _ in engine })
        weak var released = player
        try player?.load(URL(fileURLWithPath: "/sample.mp3"))
        player?.play(); player?.play(); player?.pause(); player?.play()
        player = nil
        XCTAssertNil(released)
        XCTAssertEqual(engine.stops, 1)
        XCTAssertFalse(engine.isPlaying)
    }
}
