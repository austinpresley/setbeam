import AppKit
import AVFoundation
import Combine
import CoreMedia
import XCTest
@testable import SetbeamApp
@testable import SetbeamCore

final class DirectScreenMonitorTests: XCTestCase {
    @MainActor func testCoalescedReplacementClearsLayersAndKeepsCapturePTS() throws {
        let feed = DirectScreenPreview(), original = UUID(), replacement = UUID()
        let player = NativePreview(tools: URL(fileURLWithPath: "/nonexistent"))
        defer { player.stop() }
        var pixel: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(nil, 64, 36, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                                           [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixel), kCVReturnSuccess)
        let source = try XCTUnwrap(pixel)
        let pts = CMTime(value: 987_654_321_123, timescale: 1_000_000_000)
        let duration = CMTime(value: 1, timescale: 1)
        feed.begin(original)
        feed.submit(source, generation: original, capturePTS: pts, duration: duration, frameRate: 1)
        player.start(screenPreview: feed, fallbackURL: "unused")
        XCTAssertTrue(player.hasFreshScreenPicture(for: original))
        XCTAssertEqual(player.picture?.displaySample?.presentationTimeStamp, pts)
        XCTAssertEqual(player.picture?.displaySample?.duration, duration)
        var pictures: [Bool] = []
        let observations = player.pictures.sink { pictures.append($0 != nil) }
        defer { observations.cancel() }

        feed.retire(original)
        feed.begin(replacement)
        feed.submit(source, generation: replacement, capturePTS: pts + duration, duration: duration, frameRate: 1)
        XCTAssertFalse(player.hasFreshScreenPicture(for: original))
        XCTAssertFalse(player.hasFreshScreenPicture(for: replacement), "A replacement must publish its own picture.")
        player.checkHealth(sourceAvailable: false)
        XCTAssertEqual(pictures, [true, false, true])
        XCTAssertEqual(player.picture?.displaySample?.presentationTimeStamp, pts + duration)
        XCTAssertTrue(player.hasFreshScreenPicture(for: replacement))
        XCTAssertNil(player.decoderGeneration)

        var soundProblems: [String] = []
        player.onSoundUnavailable = { soundProblems.append($0) }
        player.muted = false
        player.checkHealth(sourceAvailable: true, screenGeneration: replacement)
        player.checkHealth(sourceAvailable: true, screenGeneration: replacement)
        XCTAssertEqual(soundProblems, ["This input did not provide local sound. Video monitoring continues."])
        XCTAssertTrue(player.hasFreshScreenPicture(for: replacement))
    }

    /// Uses only windows created by this test, owned helper groups, and loopback ports chosen at runtime.
    @MainActor func testGeneratedWindowOnPackagedRelay() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["SETBEAM_TEST_DIRECT_SCREEN_WINDOW"] == "1" else { throw XCTSkip("Generated ScreenCaptureKit window check is opt-in.") }
        guard CGPreflightScreenCaptureAccess() else { throw XCTSkip("The test process needs existing Screen Recording access.") }
        let tools = URL(fileURLWithPath: try XCTUnwrap(environment["SETBEAM_TEST_TOOLS"]))
        let fixtures = URL(fileURLWithPath: try XCTUnwrap(environment["SETBEAM_TEST_FIXTURES"]))
        let probe = URL(fileURLWithPath: try XCTUnwrap(environment["SETBEAM_TEST_PROBE"]))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("setbeam-direct-window-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }

        let fixture = try ManagedChild(name: "Generated Setbeam source", executable: probe,
            arguments: ["--window-fixture", "--title", "Setbeam direct preview fixture", "--frame", "550,160,368,224"], directory: directory)
        defer { fixture.stop() }
        let windowID = try await waitFor("the fixture window") {
            fixture.capturedOutput.split(separator: "\n").first { $0.hasPrefix("window ") }.flatMap { UInt32($0.dropFirst(7)) }
        }
        let source = VideoSource.macWindow(MacWindowIdentity(windowID: windowID, processID: fixture.processID,
                                               processStart: try XCTUnwrap(MacProcess.startTime(fixture.processID))))
        let runtime = MediaRuntime(paths: RuntimePaths(tools: tools, fixtures: fixtures))
        let feed = try XCTUnwrap(runtime.directScreenPreview, "Enable SETBEAM_DIRECT_SCREEN_PREVIEW=1.")
        let player = NativePreview(tools: tools)
        let gateway = ViewerGateway(assets: AppAssets.viewerAssets)

        let layers = [AVSampleBufferDisplayLayer(), AVSampleBufferDisplayLayer()]
        var enqueues = [0, 0]
        let observations = player.pictures.sink { picture in
            for (index, layer) in layers.enumerated() {
                let renderer = layer.sampleBufferRenderer
                if let sample = picture?.displaySample, renderer.isReadyForMoreMediaData {
                    renderer.enqueue(sample)
                    enqueues[index] += 1
                } else if picture == nil {
                    renderer.flush(removingDisplayedImage: true, completionHandler: nil)
                }
            }
        }
        defer {
            player.stop(); gateway.stop()
            observations.cancel()
        }

        func update() async -> RuntimeSnapshot {
            let state = await runtime.snapshot()
            player.checkHealth(sourceAvailable: state.sourceAvailable, screenGeneration: state.readyScreenPreviewGeneration)
            gateway.update(ViewerSession(token: state.guestToken, title: "Generated test window", sample: false,
                                         state: state.session.audience, playback: state.audience, revision: state.audienceRevision))
            return state
        }
        func status(_ base: URL) async throws -> (Int, String?) {
            let (body, response) = try await URLSession.shared.data(from: base.appendingPathComponent("state.json"))
            let state = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["state"] as? String
            return (try XCTUnwrap(response as? HTTPURLResponse).statusCode, state)
        }

        do {
            await runtime.setVideoSettings(screenFrameRate: .fps1)
            _ = try await runtime.prepare(source: source, viewerAddress: "127.0.0.1")
            let privateURL = await runtime.localRTSP()
            player.start(screenPreview: feed, fallbackURL: privateURL)
            let first = try await waitFor("matching private readiness and first direct picture") {
                let state = await update()
                guard let generation = state.readyScreenPreviewGeneration, player.hasFreshScreenPicture(for: generation) else { return nil as UUID? }
                return generation
            }
            _ = try await waitFor("both native layers to accept direct pictures") {
                enqueues.allSatisfy { $0 > 0 } ? true : nil
            }
            XCTAssertNil(player.decoderGeneration)
            let warm = try XCTUnwrap(feed.snapshot.frame?.submittedAt)
            let next = try await waitFor("next 1 fps direct picture") {
                (feed.snapshot.frame?.submittedAt).flatMap { $0 > warm ? $0 : nil }
            }
            XCTAssertGreaterThanOrEqual(next - warm, .milliseconds(750))
            XCTAssertLessThan(next - warm, .milliseconds(1400))
            let directSize = try XCTUnwrap(player.pictureSize)
            let relay = try await LocalFrameExport.readRelayPicture(url: privateURL, tools: tools)
            XCTAssertEqual(relay.size, directSize)
            XCTAssertEqual(CVPixelBufferGetPixelFormatType(relay.pixelBuffer), kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
            let matrix = CVBufferCopyAttachment(relay.pixelBuffer, kCVImageBufferYCbCrMatrixKey, nil) as? String
            XCTAssertEqual(matrix, kCVImageBufferYCbCrMatrix_ITU_R_601_4 as String)
            let export = directory.appendingPathComponent("relay.jpg")
            try LocalFrameExport.save(relay, to: export)
            XCTAssertNotNil(NSImage(contentsOf: export))
            print("PASS: two native renderers accepted direct frames, 1 fps interval \(next - warm), \(Int(directSize.width))x\(Int(directSize.height)) private JPEG export, BT.601 video range")

            let port = try await gateway.start(address: "127.0.0.1")
            _ = try await runtime.startSharing()
            let live = try await waitFor("live audience") {
                let state = await update()
                return state.audienceAvailable ? state : nil
            }
            let link = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/s/\(live.guestToken)/"))
            let liveStatus = try await status(link)
            XCTAssertEqual(liveStatus.1, "live")
            let beforeHold = player.diagnostics.publishedFrames
            try await runtime.setHold(true)
            _ = try await waitFor("same-link Hold and advancing direct monitor") {
                let state = await update()
                return state.session.holding && state.audienceAvailable && player.diagnostics.publishedFrames > beforeHold ? true : nil
            }
            let heldStatus = try await status(link)
            XCTAssertEqual(heldStatus.1, "holding")
            let heldPicture = try await LocalFrameExport.readRelayPicture(url: runtime.localRTSP("live"), tools: tools)
            XCTAssertEqual(heldPicture.size, CGSize(width: 1280, height: 720))

            let owned = await runtime.processIDs()
            let sourcePID = try XCTUnwrap(owned.dropFirst().first)
            XCTAssertEqual(kill(sourcePID, SIGKILL), 0)
            _ = try await waitFor("retired private source clears even under Hold") {
                let state = await update()
                return state.readyScreenPreviewGeneration != first && !player.hasFreshScreenPicture(for: first) && state.session.holding ? true : nil
            }
            let recovered = try await waitFor("watchdog restarts the same window with a new capture generation") {
                let state = await update()
                guard let generation = state.readyScreenPreviewGeneration, generation != first, player.hasFreshScreenPicture(for: generation) else { return nil as UUID? }
                return generation
            }
            XCTAssertEqual(feed.snapshot.generation, recovered)
            try await runtime.setHold(false)
            _ = try await waitFor("same-link Resume") {
                let state = await update()
                return !state.session.holding && state.audienceAvailable ? true : nil
            }
            let resumedStatus = try await status(link)
            XCTAssertEqual(resumedStatus.1, "live")
            await runtime.stopSharing()
            _ = await update()
            let stoppedStatus = try await status(link)
            XCTAssertEqual(stoppedStatus.0, 404)
            let beforeStop = player.diagnostics.publishedFrames
            _ = try await waitFor("direct preview after Stop") {
                let state = await update()
                return state.sourceAvailable && !state.session.sharing && player.diagnostics.publishedFrames > beforeStop ? true : nil
            }
            XCTAssertNil(player.decoderGeneration)

            // An independently stalled direct feed may fall back only with private
            // readiness for its own capture. The real private window relay is still running.
            let stalled = DirectScreenPreview()
            stalled.begin(recovered)
            let fallback = NativePreview(audioEnabled: false, tools: tools)
            defer { fallback.stop() }
            fallback.start(screenPreview: stalled, fallbackURL: privateURL)
            fallback.checkHealth(sourceAvailable: true, screenGeneration: first)
            try await Task.sleep(for: .seconds(8.2))
            XCTAssertNil(fallback.decoderGeneration)
            fallback.checkHealth(sourceAvailable: true, screenGeneration: recovered)
            _ = try await waitFor("private RTSP fallback after a direct delivery stall") {
                fallback.decoderGeneration != nil && fallback.hasFreshScreenPicture(for: recovered) ? true : nil
            }
            stalled.retire(recovered)
            fallback.checkHealth(sourceAvailable: false)
            XCTAssertNil(fallback.decoderGeneration)
            XCTAssertNil(fallback.picture)
            await fallback.waitForRetirement()

            await runtime.shutdown()
            _ = await update()
            XCTAssertNil(player.picture)
            XCTAssertNil(feed.snapshot.generation)
            print("PASS: same-link Hold, private publisher loss and recovery, Resume, Stop with continued direct monitoring, gated relay fallback, and shutdown clearing")
        } catch {
            print("Generated-window check failed: \(error.localizedDescription). Direct pictures: \(player.diagnostics.publishedFrames), layer enqueues: \(enqueues), relay: \(await runtime.diagnosticStatus())")
            await runtime.shutdown()
            throw error
        }
    }

    @MainActor private func waitFor<T>(_ label: String, _ check: () async -> T?) async throws -> T {
        let deadline = ContinuousClock.now + .seconds(20)
        while ContinuousClock.now < deadline {
            if let value = await check() { return value }
            try await Task.sleep(for: .milliseconds(40))
        }
        let message = "Timed out waiting for \(label)."
        XCTFail(message)
        throw SetbeamError.runtime(message)
    }
}
