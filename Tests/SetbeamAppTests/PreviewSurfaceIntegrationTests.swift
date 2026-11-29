import AVFoundation
import Combine
import Darwin
import IOSurface
import SetbeamCore
import SetbeamPreviewIPC
import XCTest
@testable import SetbeamApp

/// Run against ad-hoc or Developer ID signed bundle helpers. The fixture directory
/// contains the generated H.264/PCM-source files from the IOSurface proof.
final class PreviewSurfaceIntegrationTests: XCTestCase {
    private func inputs() throws -> (tools: URL, fixtures: URL) {
        let environment = ProcessInfo.processInfo.environment
        guard environment["SETBEAM_PREVIEW_IOSURFACE"] == "1",
              let tools = environment["SETBEAM_TEST_TOOLS"],
              let fixtures = environment["SETBEAM_IOSURFACE_FIXTURES"] else {
            throw XCTSkip("Set the opt-in flag, packaged helper path, and generated IOSurface fixture directory.")
        }
        let toolsURL = URL(fileURLWithPath: tools, isDirectory: true)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: toolsURL.appendingPathComponent("setbeam-supervisor").path))
        return (toolsURL, URL(fileURLWithPath: fixtures, isDirectory: true))
    }

    @MainActor private func waitFor(_ description: String, timeout: Double = 12, _ ready: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !ready() {
            guard Date() < deadline else { throw SetbeamError.runtime("Timed out waiting for \(description).") }
            try await Task.sleep(for: .milliseconds(30))
        }
    }

    @MainActor private func relay(tools: URL, fixture: URL) async throws -> (ManagedChild, ManagedChild, URL, String) {
        let port = try NetworkAddress.freeTCPPort()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Setbeam-surface-test-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700])
        let configuration = directory.appendingPathComponent("server.json")
        let target = "rtsp://127.0.0.1:\(port)/fixture"
        try JSONSerialization.data(withJSONObject: [
            "logLevel": "info", "api": false, "rtsp": true, "rtspAddress": "127.0.0.1:\(port)",
            "rtspTransports": ["tcp"], "rtmp": false, "hls": false, "webrtc": false,
            "srt": false, "moq": false, "writeQueueSize": 8192, "paths": ["fixture": ["source": "publisher"]]
        ]).write(to: configuration)
        do {
            let server = try ManagedChild(name: "Preview test relay", executable: tools.appendingPathComponent("mediamtx"),
                arguments: [configuration.path], directory: directory)
            try await waitFor("the ephemeral RTSP listener") { server.capturedOutput.contains("started with listeners") }
            let writer = try ManagedChild(name: "Preview test sender", executable: tools.appendingPathComponent("ffmpeg"),
                arguments: ["-nostdin", "-hide_banner", "-loglevel", "error", "-re", "-stream_loop", "-1",
                    "-i", fixture.path, "-c", "copy", "-f", "rtsp", "-rtsp_transport", "tcp", target], directory: directory)
            try await waitFor("the loopback publisher") { server.capturedOutput.contains("is publishing") }
            return (server, writer, directory, target)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    @MainActor func testSignedRTSPPictureAndPCMThroughSupervisor() async throws {
        let (tools, fixtures) = try inputs()
        for (name, width, height, fps) in [("3840x2160-30.mp4", 3840, 2160, 30), ("1920x1080-60.mp4", 1920, 1080, 60)] {
            let (server, writer, directory, url) = try await relay(tools: tools, fixture: fixtures.appendingPathComponent(name))
            let preview = NativePreview(tools: tools)
            defer {
                preview.stop(); writer.stop(); server.stop()
                try? FileManager.default.removeItem(at: directory)
            }
            preview.muted = false
            try preview.start(url: url)
            preview.checkHealth(sourceAvailable: true)
            try await waitFor("signed \(name) IOSurface video and PCM") {
                let s = preview.diagnostics
                return s.importedSurfaces >= 30 && s.publishedFrames >= 24 && s.audioSamplesScheduled >= 20
            }
            let stats = preview.diagnostics
            XCTAssertEqual(stats.width, width)
            XCTAssertEqual(stats.height, height)
            XCTAssertEqual(stats.sourceFPS, Double(fps), accuracy: 0.5)
            XCTAssertTrue(stats.audioRendering)
            XCTAssertLessThan(abs(stats.videoClockError), 0.1)
            XCTAssertNil(stats.error)
            print("Signed live \(name): \(stats.importedSurfaces) imported, \(stats.publishedFrames) published, \(stats.audioSamplesScheduled) PCM samples")
        }
    }

    @MainActor func testRetainedBuffersAcrossDecoderAndSupervisorReplacement() async throws {
        let (tools, fixtures) = try inputs()
        let fixture = fixtures.appendingPathComponent("1920x1080-60.mp4")
        let (server, writer, directory, url) = try await relay(tools: tools, fixture: fixture)
        let preview = NativePreview(tools: tools)
        defer {
            preview.stop(); writer.stop(); server.stop()
            try? FileManager.default.removeItem(at: directory)
        }
        var main: [CVPixelBuffer] = [], floating: [CVPixelBuffer] = []
        var retaining = false
        let observation = preview.pictures.sink { picture in
            guard retaining, let picture else { return }
            main.append(picture.pixelBuffer)
            floating.append(picture.pixelBuffer)
        }
        defer {
            print("Lease scenario final state: main=\(main.count) floating=\(floating.count) \(preview.diagnostics)")
            observation.cancel()
        }

        preview.muted = false
        try preview.start(url: url)
        preview.checkHealth(sourceAvailable: true)
        try await waitFor("steady playback before retaining the two sinks") {
            preview.diagnostics.publishedFrames >= 20 && preview.diagnostics.audioRendering
        }
        retaining = true
        try await waitFor("eight retained render surfaces and export pressure") {
            main.count >= 8 && preview.diagnostics.surfaceDemandFrames > 0
        }
        retaining = false
        XCTAssertEqual(main.count, 8)
        let oldGeneration = preview.decoderGeneration
        let previousPTS = preview.diagnostics.audioPTS
        try await waitFor("advancing PCM while the renderer is stalled") { preview.diagnostics.audioPTS > previousPTS + 0.2 }

        // A stalled main actor cannot make the pipe reader allocate more surfaces.
        usleep(400_000)
        preview.retry()
        XCTAssertNotEqual(preview.decoderGeneration, oldGeneration)
        try await waitFor("a replacement decoder blocked by the old renderer leases") { preview.diagnostics.surfaceDemandFrames >= 10 }
        XCTAssertEqual(preview.diagnostics.importedSurfaces, 0)
        try await waitFor("replacement PCM anchored by video timestamps while surfaces are held") {
            preview.diagnostics.audioSamplesScheduled > 0 && preview.diagnostics.audioRendering
        }
        XCTAssertEqual(preview.diagnostics.publishedFrames, 0)

        main.removeAll()
        let blocked = preview.diagnostics.surfaceDemandFrames
        try await waitFor("the floating renderer to keep holding the same budget") { preview.diagnostics.surfaceDemandFrames >= blocked + 10 }
        XCTAssertEqual(preview.diagnostics.importedSurfaces, 0)

        // Kill only this preview's owned supervisor. ManagedChild retires its
        // process group, and NativePreview falls back to the raw hardware path.
        let supervisor = preview.decoderProcessID
        XCTAssertGreaterThan(supervisor, 0)
        XCTAssertEqual(getpgid(supervisor), supervisor)
        XCTAssertEqual(kill(supervisor, SIGKILL), 0)
        let replacement = preview.decoderGeneration
        try await waitFor("the watchdog to replace the failed supervisor") { preview.decoderGeneration != replacement }
        try await waitFor("new raw frames to reach the blocked playback pool") { preview.diagnostics.decodedFrames >= 10 }
        XCTAssertEqual(preview.diagnostics.publishedFrames, 0)
        floating.removeAll()
        try await waitFor("raw fallback to reuse slots released by both renderers") { preview.diagnostics.publishedFrames >= 10 }
        XCTAssertEqual(preview.diagnostics.importedSurfaces, 0)
        XCTAssertNil(preview.diagnostics.error)
        print("Eight old IOSurfaces blocked replacement imports and raw allocations. PCM advanced under pressure and anchored again after restart. Raw resumed after both sinks released.")

        retaining = true
        try await waitFor("new raw buffers to occupy the same budget") { main.count >= 8 }
        retaining = false
        let hardwareGeneration = preview.decoderGeneration
        XCTAssertEqual(kill(preview.decoderProcessID, SIGKILL), 0)
        try await waitFor("the watchdog to start the software decoder") { preview.decoderGeneration != hardwareGeneration }
        try await waitFor("software frames to reach the blocked playback pool") { preview.diagnostics.decodedFrames >= 10 }
        XCTAssertEqual(preview.diagnostics.publishedFrames, 0)
        main.removeAll()
        floating.removeAll()
        try await waitFor("software frames after releasing the hardware renderer buffers") { preview.diagnostics.publishedFrames >= 10 }
        XCTAssertNil(preview.diagnostics.error)
        print("Raw hardware buffers also held the budget through the software decoder restart.")
    }

    @MainActor func testSignedResizeUsesRawWithoutReplacingDecoder() async throws {
        let (tools, fixtures) = try inputs()
        let fixture = fixtures.appendingPathComponent("full-range.mp4")
        let (server, writer, directory, url) = try await relay(tools: tools, fixture: fixture)
        let preview = NativePreview(audioEnabled: false, width: 384, tools: tools)
        defer {
            preview.stop(); writer.stop(); server.stop()
            try? FileManager.default.removeItem(at: directory)
        }
        try preview.start(url: url)
        preview.checkHealth(sourceAvailable: true)
        let generation = preview.decoderGeneration
        try await waitFor("raw thumbnail frames after the ineligible resize") {
            preview.diagnostics.surfaceDisabled && preview.diagnostics.publishedFrames >= 10
        }
        XCTAssertEqual(preview.decoderGeneration, generation)
        XCTAssertEqual(preview.diagnostics.width, 384)
        XCTAssertEqual(preview.diagnostics.importedSurfaces, 0)
        let picture = try XCTUnwrap(preview.picture)
        XCTAssertEqual(CVPixelBufferGetPixelFormatType(picture.pixelBuffer), kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        XCTAssertEqual(picture.size.width / picture.size.height, 4.0 / 3, accuracy: 0.01)
        XCTAssertEqual(CVBufferCopyAttachment(picture.pixelBuffer, kCVImageBufferYCbCrMatrixKey, nil) as? String,
            kCVImageBufferYCbCrMatrix_ITU_R_601_4 as String)
        print("Ineligible signed thumbnail stayed on the same supervised decoder with the original full range and display aspect.")

        let fullPreview = NativePreview(audioEnabled: false, tools: tools)
        defer { fullPreview.stop() }
        try fullPreview.start(url: url)
        try await waitFor("the full-range visible raster") { fullPreview.diagnostics.publishedFrames >= 10 }
        let visible = try XCTUnwrap(fullPreview.picture)
        XCTAssertEqual(CVPixelBufferGetWidth(visible.pixelBuffer), 1302)
        XCTAssertEqual(CVPixelBufferGetHeight(visible.pixelBuffer), 732)
        XCTAssertEqual(visible.size.width / visible.size.height, 4.0 / 3, accuracy: 0.01)
        XCTAssertEqual(CVPixelBufferGetPixelFormatType(visible.pixelBuffer), kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        print("Full-range visible raster 1302×732 kept its 4:3 display aspect and full-range pixel format.")
    }
    @MainActor func testSignedMain10DecodesInSoftwareAndKeepsPCM() async throws {
        let (tools, fixtures) = try inputs()
        let fixture = fixtures.appendingPathComponent("main10.mp4")
        try XCTSkipUnless(FileManager.default.isReadableFile(atPath: fixture.path), "Generate an HEVC Main 10 fixture named main10.mp4.")
        let (server, writer, directory, url) = try await relay(tools: tools, fixture: fixture)
        let preview = NativePreview(tools: tools)
        defer {
            preview.stop(); writer.stop(); server.stop()
            try? FileManager.default.removeItem(at: directory)
        }
        preview.muted = false
        try preview.start(url: url)
        preview.checkHealth(sourceAvailable: true)
        let generation = preview.decoderGeneration
        try await waitFor("software picture and PCM for HEVC Main 10") {
            let stats = preview.diagnostics
            return stats.surfaceDisabled && stats.publishedFrames >= 12 && stats.audioSamplesScheduled > 0
        }
        XCTAssertEqual(preview.decoderGeneration, generation)
        XCTAssertEqual(preview.diagnostics.importedSurfaces, 0)
        XCTAssertEqual(preview.diagnostics.width, 960)
        XCTAssertEqual(preview.diagnostics.height, 540)
        XCTAssertNil(preview.diagnostics.error)
        print("Unsupported HEVC Main 10 stayed on the same decoder and published software NV12 with PCM.")
    }

    func testSurfaceSenderMustBelongToTheOwnedSupervisor() throws {
        let inbox = sb_preview_open_inbox()
        XCTAssertNotEqual(inbox, 0)
        defer { sb_preview_close_inbox(inbox) }
        // A second valid port is enough to test the audit check before import.
        let descriptor = sb_preview_open_inbox()
        XCTAssertNotEqual(descriptor, 0)
        defer { sb_preview_close_inbox(descriptor) }
        var receiver = SBPreviewReceiver(inbox: inbox, nonce: 123, supervisor: getpid(), sender: 0, sender_version: 0)
        XCTAssertEqual(sb_preview_send(inbox, descriptor, 123, 1), KERN_SUCCESS)
        var received: mach_port_t = 0
        XCTAssertFalse(sb_preview_receive(&receiver, 1, &received))
        XCTAssertEqual(received, 0)
        XCTAssertEqual(receiver.sender, 0)
    }

}
