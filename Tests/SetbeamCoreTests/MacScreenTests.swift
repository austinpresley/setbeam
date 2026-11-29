import CoreVideo
import Darwin
import XCTest
import ScreenCaptureKit
@testable import SetbeamCore

final class MacScreenTests: XCTestCase {
    func testIdleRetainsTheLastFrameAndLossClearsItForEitherSource() {
        XCTAssertEqual(ScreenFrameUpdate(status: SCFrameStatus.complete.rawValue, hasImage: true), .replace)
        XCTAssertEqual(ScreenFrameUpdate(status: SCFrameStatus.idle.rawValue, hasImage: false), .retain)
        for status in [SCFrameStatus.suspended.rawValue, SCFrameStatus.blank.rawValue, SCFrameStatus.complete.rawValue, nil] {
            XCTAssertEqual(ScreenFrameUpdate(status: status, hasImage: false), .clear)
        }
        XCTAssertEqual(ScreenFrameUpdate(status: SCFrameStatus.stopped.rawValue, hasImage: false), .stop)
    }

    func testStaticCadenceKeepsSendingAndReturnsToFullRateOnChange() {
        var cadence = ScreenFrameCadence(frameRate: 30)
        cadence.pictureChanged(at: 0)
        for frame in 0..<8 {
            let time = Double(frame) / 30
            XCTAssertTrue(cadence.shouldSubmit(at: time, fixed: false))
            cadence.attempted(at: time, submitted: true)
        }
        let still = 7.0 / 30 + 0.5
        XCTAssertEqual(cadence.timerSchedule(at: 0.3, hasPicture: true, fixed: false, displayCheck: nil), .deadline(still))
        XCTAssertFalse(cadence.shouldSubmit(at: 0.3, fixed: false))
        XCTAssertTrue(cadence.shouldSubmit(at: still, fixed: false))
        cadence.attempted(at: still, submitted: true)
        XCTAssertEqual(cadence.timerSchedule(at: still, hasPicture: true, fixed: false, displayCheck: nil), .deadline(still + 0.5))
        XCTAssertEqual(cadence.timerSchedule(at: still, hasPicture: true, fixed: true, displayCheck: nil), .burst)

        // A change before a pending still refresh can be sent immediately,
        // followed by another access unit one frame later for the Annex B parser.
        let changed = still + 0.3
        cadence.pictureChanged(at: changed)
        XCTAssertEqual(cadence.timerSchedule(at: changed, hasPicture: true, fixed: false, displayCheck: nil), .burst)
        XCTAssertLessThanOrEqual(cadence.nextAttempt, changed)
        XCTAssertTrue(cadence.shouldSubmit(at: changed, fixed: false))
        XCTAssertTrue(cadence.shouldSubmit(at: changed + 1.0 / 30, fixed: false))

        var slow = ScreenFrameCadence(frameRate: 5)
        slow.pictureChanged(at: 0.01)
        XCTAssertTrue(slow.shouldSubmit(at: 0.21, fixed: false))
        XCTAssertTrue(slow.shouldSubmit(at: 0.41, fixed: false))
    }

    func testBlockedStillRefreshRetriesAtCaptureRate() {
        var cadence = ScreenFrameCadence(frameRate: 30)
        cadence.attempted(at: 1, submitted: true)
        XCTAssertEqual(cadence.timerSchedule(at: 1, hasPicture: true, fixed: false, displayCheck: nil), .deadline(1.5))
        cadence.attempted(at: 1.5, submitted: false)
        let next = 1.5 + 1.0 / 30
        XCTAssertEqual(cadence.timerSchedule(at: 1.5, hasPicture: true, fixed: false, displayCheck: nil), .deadline(next))
        XCTAssertTrue(cadence.shouldSubmit(at: next, fixed: false))
        cadence.attempted(at: next, submitted: true)
        XCTAssertEqual(cadence.timerSchedule(at: next, hasPicture: true, fixed: false, displayCheck: nil), .deadline(next + 0.5))
    }

    func testDisplayModeChecksKeepTheirDeadlineWithoutPictures() {
        var cadence = ScreenFrameCadence()
        cadence.pictureChanged(at: 1)
        XCTAssertEqual(cadence.timerSchedule(at: 1, hasPicture: false, fixed: true, displayCheck: 1.5), .deadline(1.5))
        XCTAssertEqual(cadence.timerSchedule(at: 1, hasPicture: false, fixed: false, displayCheck: nil), .deadline(.infinity))
        cadence.attempted(at: 2, submitted: true)
        XCTAssertEqual(cadence.timerSchedule(at: 2, hasPicture: true, fixed: false, displayCheck: 2.2), .deadline(2.2))
    }

    func testCapturePresetsRetainAdaptiveCadenceAboveTwoFPS() {
        for rate in VideoFrameRate.allCases {
            let fps = rate.captureRate(for: 30)
            XCTAssertEqual(ScreenFrameCadence.adapts(fps: fps), ScreenFrameCadence.adaptationEnabled && fps > 2)
        }
    }

    func testExactDuplicateCheckIgnoresPaddingAndDetectsChromaChanges() throws {
        func buffer(padding: UInt8) throws -> CVPixelBuffer {
            var pixel: CVPixelBuffer?
            let attributes = [kCVPixelBufferBytesPerRowAlignmentKey: 64] as CFDictionary
            XCTAssertEqual(CVPixelBufferCreate(nil, 34, 20, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, attributes, &pixel), kCVReturnSuccess)
            let result = try XCTUnwrap(pixel)
            CVPixelBufferLockBaseAddress(result, [])
            defer { CVPixelBufferUnlockBaseAddress(result, []) }
            for plane in 0..<2 {
                let base = try XCTUnwrap(CVPixelBufferGetBaseAddressOfPlane(result, plane))
                let stride = CVPixelBufferGetBytesPerRowOfPlane(result, plane)
                XCTAssertGreaterThan(stride, 34)
                for row in 0..<CVPixelBufferGetHeightOfPlane(result, plane) {
                    memset(base + stride * row, Int32(padding), stride)
                    memset(base + stride * row, 128, 34)
                }
            }
            return result
        }
        let original = try buffer(padding: 42)
        let next = try buffer(padding: 56)
        XCTAssertTrue(ScreenPixels.equal(original, next))
        CVPixelBufferLockBaseAddress(next, [])
        CVPixelBufferGetBaseAddressOfPlane(next, 1)?.storeBytes(of: UInt8(127), as: UInt8.self)
        CVPixelBufferUnlockBaseAddress(next, [])
        XCTAssertFalse(ScreenPixels.equal(original, next))
    }

    func testRetirementWaitsForEnqueuedStopsInOrder() async {
        let retirement = ScreenCaptureRetirement()
        let gate = RetirementGate()
        retirement.enqueue { await gate.stopFirst() }
        retirement.enqueue { await gate.stopSecond() }
        await gate.releaseFirst()
        await retirement.wait()
        let completed = await gate.completed
        XCTAssertEqual(completed, [1, 2])
    }

    func testScreenValidationRequiresDisplayUUID() throws {
        for invalid in ["", "1", "display", "00000000"] {
            XCTAssertThrowsError(try VideoSource.macScreen(displayUUID: invalid).validated())
        }
        let id = UUID().uuidString
        XCTAssertEqual(try VideoSource.macScreen(displayUUID: id).validated(), .macScreen(displayUUID: id))
    }
    func testProvenDisplayRestoresIdentityPrivately() throws {
        let suite = "screen-tests-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let id = UUID().uuidString
        let store = ProvenSetupStore(defaults: defaults)
        try store.confirm(SourceSetup(kind: .macScreen, name: "This Mac's screen", videoID: id))
        let restored = try XCTUnwrap(ProvenSetupStore(defaults: defaults).setup)
        XCTAssertEqual(restored.videoID, id)
        XCTAssertEqual(try restored.source(), .macScreen(displayUUID: id))
        XCTAssertFalse(SessionState().sharing)
    }
    func testSelectionNeverSubstitutesAnotherDisplay() throws {
        let wanted = MacDisplay(id: UUID().uuidString, name: "Studio", width: 1920, height: 1080, frameRate: 60)
        let other = MacDisplay(id: UUID().uuidString, name: "Studio", width: 1920, height: 1080, frameRate: 60)
        XCTAssertThrowsError(try MacDisplay.resolve(wanted.id, in: [other]))
        XCTAssertEqual(try MacDisplay.resolve(wanted.id.lowercased(), in: [other, wanted]), wanted)
    }
    func testManagedPublisherReceivesExplicitStandardInput() async throws {
        let pipe = Pipe()
        let child = try ManagedChild(name: "stdin check", executable: URL(fileURLWithPath: "/usr/bin/wc"),
                                     arguments: ["-c"], directory: FileManager.default.temporaryDirectory,
                                     standardInput: pipe.fileHandleForReading)
        defer { child.stop() }
        try pipe.fileHandleForReading.close()
        try pipe.fileHandleForWriting.write(contentsOf: Data(repeating: 42, count: 4096))
        try pipe.fileHandleForWriting.close()
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline && !child.capturedOutput.contains("4096") {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(child.capturedOutput.contains("4096"))
    }
    func testDimensionsPreservePixelsAndCapAt4K() {
        let hd = MacDisplay.dimensions(width: 1920, height: 1080)
        XCTAssertEqual(hd.0, 1920); XCTAssertEqual(hd.1, 1080)
        let large = MacDisplay.dimensions(width: 6016, height: 3384)
        XCTAssertEqual(large.0, 3840); XCTAssertEqual(large.1, 2160)
        let portrait = MacDisplay.dimensions(width: 2160, height: 3840)
        XCTAssertEqual(portrait.0, 1214); XCTAssertEqual(portrait.1, 2160)
    }

    func testScreenPipeFramesAreStampedOnArrival() {
        // +genpts under stream copy produced ~11 µs frame steps on the relay; arrival time gives 1/fps.
        let arguments = MediaRuntime.screenInputArguments(frameRate: 60)
        XCTAssertEqual(Array(arguments.prefix(2)), ["-use_wallclock_as_timestamps", "1"])
        XCTAssertFalse(arguments.contains("+genpts"))
        XCTAssertEqual(arguments.suffix(2), ["-i", "pipe:0"])
    }
}


private actor RetirementGate {
    private(set) var completed: [Int] = []
    private var released = false
    private var waiting: CheckedContinuation<Void, Never>?

    func stopFirst() async {
        if !released { await withCheckedContinuation { waiting = $0 } }
        completed.append(1)
    }
    func stopSecond() { completed.append(2) }
    func releaseFirst() {
        released = true
        waiting?.resume()
        waiting = nil
    }
}
