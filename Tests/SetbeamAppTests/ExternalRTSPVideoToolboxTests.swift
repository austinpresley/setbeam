import XCTest
import Darwin
import Combine
@testable import SetbeamApp
@testable import SetbeamCore

@MainActor final class ExternalRTSPVideoToolboxTests: XCTestCase {
    func testLiveRTSPColorEligibilityAndSoftwareFallback() async throws {
        try await checkLiveRTSP(timingOnly: false)
    }

    func testLiveRTSPKeepsDistinctPictureTimestamps() async throws {
        try await checkLiveRTSP(timingOnly: true)
    }

    private func checkLiveRTSP(timingOnly: Bool) async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let fixtureFFmpeg = environment["SETBEAM_TEST_FIXTURE_FFMPEG"] else {
            throw XCTSkip("Set SETBEAM_TEST_FIXTURE_FFMPEG to an FFmpeg with libx264 and libx265.")
        }
        let experiment = environment["SETBEAM_EXPERIMENTAL_RTSP_VIDEOTOOLBOX"] == "1"
        let generator = URL(fileURLWithPath: fixtureFFmpeg)
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let tools = environment["SETBEAM_TEST_TOOLS"].map { URL(fileURLWithPath: $0) } ?? root.appendingPathComponent("Vendor/bin")
        let fixtures = environment["SETBEAM_TEST_FIXTURES"].map { URL(fileURLWithPath: $0) } ?? root.appendingPathComponent("Fixtures")
        let paths = RuntimePaths(tools: tools, fixtures: fixtures)
        let browserNode = environment["SETBEAM_RTSP_TEST_NODE"]
        let work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: work) }

        let config = work.appendingPathComponent("rtsp.yml")
        let port = try NetworkAddress.freeTCPPort()
        try """
        rtspAddress: 127.0.0.1:\(port)
        rtspTransports: [tcp]
        rtmp: false
        hls: false
        webrtc: false
        srt: false
        moq: false
        paths:
          all_others:
        """.write(to: config, atomically: true, encoding: .utf8)
        let server = try ManagedChild(name: "Fixture MediaMTX", executable: tools.appendingPathComponent("mediamtx"),
                                      arguments: [config.path], directory: work)
        let serverPID = server.processID
        defer { server.stop(timeout: 0) }
        try await wait("fixture RTSP listener") { server.capturedOutput.contains("[RTSP] started") || !server.isRunning }
        XCTAssertTrue(server.isRunning, server.capturedOutput)

        let bt709 = "colorprim=bt709:transfer=bt709:colormatrix=bt709"
        let hevc = "pools=1:frame-threads=1:log-level=error"
        let cases: [(name: String, codec: [String], sar: String, direct: Bool)] = [
            ("h264-709", ["-c:v", "libx264", "-x264-params", bt709 + ":fullrange=off"], "1", true),
            ("hevc-jitter", ["-c:v", "libx265", "-x265-params", hevc + ":" + bt709 + ":range=limited"], "1", true),
            ("hevc-709", ["-c:v", "libx265", "-x265-params", hevc + ":" + bt709 + ":range=limited"], "1", true),
            ("h264-b-frames", ["-c:v", "libx264", "-x264-params", bt709 + ":fullrange=off:b-adapt=0"], "1", true),
            ("hevc-b-frames", ["-c:v", "libx265", "-x265-params", hevc + ":" + bt709 + ":range=limited:b-adapt=0"], "1", true),
            ("h264-full", ["-c:v", "libx264", "-x264-params", bt709 + ":fullrange=on"], "1", false),
            ("h264-bt601", ["-c:v", "libx264", "-x264-params",
                           "colorprim=smpte170m:transfer=smpte170m:colormatrix=smpte170m:fullrange=off"], "1", false),
            ("h264-nosar", ["-c:v", "libx264", "-x264-params", bt709 + ":fullrange=off"], "0/1", false),
            ("h264-nonsquare", ["-c:v", "libx264", "-x264-params", bt709 + ":fullrange=off"], "4/3", false),
            ("h264-untagged", ["-c:v", "libx264"], "1", false),
            ("hevc-untagged", ["-c:v", "libx265", "-x265-params", hevc], "1", false),
            ("hevc-main10", ["-c:v", "libx265", "-x265-params", hevc + ":" + bt709 + ":range=limited", "-pix_fmt", "yuv420p10le"], "1", false),
            ("h264-changing", [], "1", true),
        ]
        for fixture in cases {
            let jitter = fixture.name == "hevc-jitter"
            guard jitter == timingOnly else { continue }
            let changesInPlace = fixture.name == "h264-changing"
            guard experiment || (fixture.direct && !changesInPlace) else { continue }
            let startsDirect = experiment && fixture.direct
            let fallsBack = experiment && !fixture.direct
            let hasBFrames = fixture.name.hasSuffix("-b-frames")
            let asset = work.appendingPathComponent("\(fixture.name).mkv")
            let full = fixture.name == "h264-full"
            let levels = full ? [0, 255, 81, 145] : [16, 235, 81, 145]
            let y = "if(lt(Y,H/2),if(lt(X,W/2),\(levels[0]),\(levels[1])),if(lt(X,W/2),81,145))"
            let u = "if(lt(Y,H/2),128,if(lt(X,W/2),90,54))"
            let v = "if(lt(Y,H/2),128,if(lt(X,W/2),240,34))"
            let bars = "nullsrc=s=320x180:r=24,geq=lum='if(lt(Y,8),16+mod(N,24)*9,\(y))':cb='\(u)':cr='\(v)'"
            let filter = bars + ",setsar=\(fixture.sar)"
            if jitter {
                // Two frames can occupy adjacent 30 fps select buckets and the same
                // 24 fps encoder tick. Keep the alternating input PTS in the fixture.
                try await run(generator, ["-v", "error", "-f", "lavfi", "-i", filter,
                    "-f", "lavfi", "-i", "sine=frequency=731:sample_rate=48000", "-t", "24", "-g", "24", "-bf", "0",
                    "-vf", "settb=1/90000,setpts='3750*N-2025*mod(N,2)'",
                    "-enc_time_base:v", "filter", "-fps_mode", "passthrough", "-c:a", "libopus", "-ac", "2"]
                    + fixture.codec + [asset.path], in: work)
            } else if changesInPlace {
                try await makeChangingFixture(generator, output: asset, in: work)
            } else {
                try await run(generator, ["-v", "error", "-f", "lavfi", "-i", filter,
                    "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000", "-t", hasBFrames ? "12" : "3",
                    "-g", "24", "-bf", hasBFrames ? "3" : "0",
                    "-c:a", "libopus"] + fixture.codec + [asset.path], in: work)
            }
            if hasBFrames {
                let inputFrames = try await run(tools.appendingPathComponent("ffprobe"),
                    ["-v", "error", "-select_streams", "v:0", "-show_entries", "frame=pict_type",
                     "-read_intervals", "%+#24", "-of", "default=noprint_wrappers=1", asset.path], in: work)
                let reordered = inputFrames.split(whereSeparator: \.isNewline).filter { $0 == "pict_type=B" }.count
                XCTAssertGreaterThan(reordered, 0, fixture.name)
                print("\(fixture.name) fixture contains \(reordered) B pictures in its first 24 packets")
            }

            let address = "rtsp://127.0.0.1:\(port)/\(fixture.name)"
            let sender = try ManagedChild(name: fixture.name, executable: tools.appendingPathComponent("ffmpeg"),
                arguments: ["-nostdin", "-v", "error", "-progress", "pipe:1", "-re", "-stream_loop", "-1", "-i", asset.path,
                            "-c", "copy", "-f", "rtsp", "-rtsp_transport", "tcp", address], directory: work)
            let senderPID = sender.processID
            defer { sender.stop(timeout: 0) }
            try await wait("\(fixture.name) publisher") { sender.lastVideoFrameAt != nil || !sender.isRunning }
            XCTAssertTrue(sender.isRunning, sender.recentError)

            let log = SessionLog()
            log.configure(directory: work.appendingPathComponent(fixture.name))
            let runtime = MediaRuntime(paths: paths, log: log)
            let preview = NativePreview(audioEnabled: false, tools: tools)
            var gateway: ViewerGateway?
            var gatewayUpdates: Task<Void, Never>?
            var browser: ManagedChild?
            let recoveryFile = work.appendingPathComponent("audience-recovered")
            defer {
                browser?.stop(timeout: 0)
                gatewayUpdates?.cancel()
                gateway?.stop()
                preview.stop()
            }
            do {
                _ = try await runtime.prepare(source: .network(address), viewerAddress: "127.0.0.1")
                try await wait("\(fixture.name) private path") { await runtime.snapshot().sourceAvailable }
                let privatePIDs = await runtime.processIDs()
                let start = try await runtime.startSharing()
                try await wait("\(fixture.name) audience path") { await runtime.snapshot().audienceAvailable }
                let live = await runtime.snapshot()
                let status = await runtime.diagnosticStatus()
                XCTAssertEqual(status["audienceVideoToolbox"] as? Bool, startsDirect, fixture.name)
                XCTAssertEqual(live.audienceRevision, start.audienceRevision + (fallsBack ? 1 : 0), fixture.name)
                XCTAssertEqual(live.guestToken, start.guestToken)
                let livePIDs = await runtime.processIDs()
                XCTAssertEqual(livePIDs.prefix(2), privatePIDs[...])
                XCTAssertTrue(live.sourceHasAudio && live.audienceHasAudio)
                if changesInPlace {
                    try preview.start(url: await runtime.localRTSP())
                    preview.checkHealth(sourceAvailable: true)
                    if let browserNode {
                        let host = ViewerGateway(assets: AppAssets.viewerAssets)
                        gateway = host
                        let viewerPort = try await host.start(address: "127.0.0.1")
                        let updates = await runtime.updates()
                        gatewayUpdates = Task {
                            for await state in updates {
                                host.update(ViewerSession(token: state.guestToken, title: "RTSP format-change fixture",
                                    sample: true, state: state.session.audience, playback: state.audience,
                                    revision: state.audienceRevision))
                            }
                        }
                        let link = work.appendingPathComponent("viewer-url")
                        try "http://127.0.0.1:\(viewerPort)/s/\(live.guestToken)/".write(to: link, atomically: true, encoding: .utf8)
                        let script = root.appendingPathComponent("scripts/check-rtsp-format-browser.js")
                        browser = try ManagedChild(name: "Chrome RTSP recovery", executable: URL(fileURLWithPath: browserNode),
                            arguments: [script.path, link.path, recoveryFile.path, environment["PLAYWRIGHT_MODULE"] ?? "",
                                        environment["SETBEAM_TEST_CHROME"] ?? ""], directory: work)
                    }
                    try await wait("private monitor before format change") { preview.diagnostics.publishedFrames > 4 }
                }
                let previewGeneration = preview.decoderGeneration
                let previewBefore = preview.diagnostics.publishedFrames
                var previousFrame = ContinuousClock.now
                var maximumFrameGap: Duration = .zero
                let monitor = preview.pictures.sink { picture in
                    guard picture != nil else { return }
                    let now = ContinuousClock.now
                    maximumFrameGap = max(maximumFrameGap, previousFrame.duration(to: now))
                    previousFrame = now
                }
                defer { monitor.cancel() }

                let picture = work.appendingPathComponent("\(fixture.name).yuv")
                let decoded = work.appendingPathComponent("\(fixture.name).json")
                let liveURL = await runtime.localRTSP("live")
                try await run(tools.appendingPathComponent("ffprobe"),
                    ["-v", "error", "-analyzeduration", "1000000", "-rtsp_transport", "tcp", "-read_intervals", "%+#150", "-show_frames", "-show_entries",
                     "frame=media_type,pts,color_range,color_space,color_primaries,color_transfer,sample_aspect_ratio",
                     "-of", "json", "-o", decoded.path, liveURL], in: work)
                let probe = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: decoded)) as? [String: Any])
                let frames = try XCTUnwrap(probe["frames"] as? [[String: Any]])
                let video = frames.filter { $0["media_type"] as? String == "video" }
                XCTAssertGreaterThan(video.count, 8, fixture.name)
                XCTAssertGreaterThan(frames.filter { $0["media_type"] as? String == "audio" }.count, 8, fixture.name)
                if hasBFrames && experiment {
                    let pts = video.compactMap { $0["pts"] as? Int }
                    let afterDecode = await runtime.snapshot()
                    let diagnostic = await runtime.diagnosticStatus()
                    XCTAssertGreaterThan(pts.count, 8, fixture.name)
                    XCTAssertTrue(zip(pts, pts.dropFirst()).allSatisfy { $0 < $1 }, "\(fixture.name) \(pts)")
                    XCTAssertEqual(afterDecode.audienceRevision, live.audienceRevision, fixture.name)
                    XCTAssertTrue(afterDecode.audienceAvailable, fixture.name)
                    XCTAssertFalse((diagnostic["audienceError"] as? String ?? "").contains("Non-monotonic DTS"), fixture.name)
                }
                if fixture.direct || full {
                    let range = full ? "pc" : "tv"
                    for frame in video {
                        XCTAssertEqual(frame["color_range"] as? String, range, fixture.name)
                        XCTAssertEqual(frame["color_space"] as? String, "bt709", fixture.name)
                        XCTAssertEqual(frame["color_primaries"] as? String, "bt709", fixture.name)
                        XCTAssertEqual(frame["color_transfer"] as? String, "bt709", fixture.name)
                        // H.264 may omit square SAR in its output SPS. A non-square value would change the picture.
                        XCTAssertEqual(frame["sample_aspect_ratio"] as? String ?? "1:1", "1:1", fixture.name)
                    }
                    try await run(generator, ["-v", "error", "-analyzeduration", "1000000", "-rtsp_transport", "tcp", "-i", liveURL, "-map", "0:v:0",
                        "-frames:v", "1", "-c:v", "rawvideo", "-pix_fmt", "+", "-f", "rawvideo", picture.path], in: work)
                    let pixels = try Data(contentsOf: picture)
                    let plane = 320 * 180
                    XCTAssertEqual(pixels.count, plane * 3 / 2, fixture.name)
                    let luma = [40 * 320 + 80, 40 * 320 + 240, 130 * 320 + 80, 130 * 320 + 240]
                    let chroma = [20 * 160 + 40, 20 * 160 + 120, 65 * 160 + 40, 65 * 160 + 120]
                    let offsets = luma + chroma.map { plane + $0 } + chroma.map { plane + plane / 4 + $0 }
                    let values = try offsets.map { try XCTUnwrap(pixels.indices.contains($0) ? Int(pixels[$0]) : nil) }
                    let expected = levels + [128, 128, 90, 54, 128, 128, 240, 34]
                    for (observed, reference) in zip(values, expected) {
                        XCTAssertLessThanOrEqual(abs(observed - reference), 3, fixture.name)
                    }
                    print("\(fixture.name) wire \(range) BT.709, Y/Cb/Cr \(values)")
                }

                if changesInPlace {
                    try await wait("software after an in-band SPS change", timeout: .seconds(30)) {
                        let state = await runtime.snapshot()
                        return state.audienceAvailable && state.audienceRevision > live.audienceRevision
                    }
                    let recovered = await runtime.snapshot()
                    let recoveredStatus = await runtime.diagnosticStatus()
                    XCTAssertEqual(recovered.audienceRevision, live.audienceRevision + 1)
                    XCTAssertEqual(recovered.audienceGeneration, live.audienceGeneration)
                    XCTAssertEqual(recovered.guestToken, start.guestToken)
                    XCTAssertEqual(recoveredStatus["audienceVideoToolbox"] as? Bool, false)
                    XCTAssertTrue(recovered.sourceAvailable && recovered.sourceHasAudio && recovered.audienceHasAudio)
                    XCTAssertGreaterThan(try XCTUnwrap(recovered.lastFrameAt), try XCTUnwrap(live.lastFrameAt))
                    let recoveredPIDs = await runtime.processIDs()
                    XCTAssertEqual(recoveredPIDs.prefix(2), privatePIDs[...])
                    XCTAssertNotEqual(recoveredPIDs.last, livePIDs.last)
                    XCTAssertNotEqual(kill(try XCTUnwrap(livePIDs.last), 0), 0)
                    if browser != nil { try Data().write(to: recoveryFile, options: .atomic) }
                    _ = try await run(tools.appendingPathComponent("ffmpeg"),
                        ["-v", "error", "-xerror", "-analyzeduration", "1000000", "-rtsp_transport", "tcp", "-i", liveURL,
                         "-map", "0:v:0", "-map", "0:a:0", "-t", "1", "-f", "null", "-"], in: work)
                    if let browser {
                        try await wait("same-tab browser playback after fallback", timeout: .seconds(35)) { !browser.isRunning }
                        XCTAssertEqual(browser.terminationStatus, 0, browser.recentError)
                        print(browser.capturedOutput)
                    }
                    XCTAssertEqual(preview.decoderGeneration, previewGeneration)
                    let previewAfter = preview.diagnostics.publishedFrames
                    XCTAssertGreaterThan(previewAfter, previewBefore + 24)
                    XCTAssertLessThan(maximumFrameGap, .seconds(1))
                    let upstreamReads = server.capturedOutput.split(whereSeparator: \.isNewline).filter {
                        $0.contains("is reading from path 'h264-changing'")
                    }
                    XCTAssertEqual(upstreamReads.count, 1)
                    print("h264-changing recovered on the same link and private publisher with \(upstreamReads.count) upstream read.")
                    print("Private monitor published \(previewAfter - previewBefore) pictures with maximum gap \(maximumFrameGap).")
                }
                if jitter && experiment {
                    // The RTP video clock is 90 kHz. A normal short source interval
                    // is about 1,710 ticks. A rounded 24 fps interval is 3,750 ticks.
                    let pts = video.compactMap { $0["pts"] as? Int }
                    let steps = zip(pts, pts.dropFirst()).map { $0.1 - $0.0 }
                    XCTAssertGreaterThan(steps.filter { (1_550...1_850).contains($0) }.count, 4, "\(steps)")
                    let stillLive = await runtime.snapshot()
                    let diagnostic = await runtime.diagnosticStatus()
                    XCTAssertTrue(stillLive.audienceAvailable, fixture.name)
                    XCTAssertEqual(stillLive.audienceRevision, start.audienceRevision, fixture.name)
                    XCTAssertEqual(diagnostic["audienceVideoToolbox"] as? Bool, true, fixture.name)
                }
                let finalLivePIDs = await runtime.processIDs()
                if fallsBack || changesInPlace {
                    let timeline = try String(contentsOf: XCTUnwrap(log.currentFile), encoding: .utf8)
                    let fallback = timeline.split(whereSeparator: \.isNewline).filter { $0.contains("audience.publisher.software-retry") }
                    XCTAssertEqual(fallback.count, 1, fixture.name)
                    XCTAssertTrue(fallback.first?.contains("rtsp-sps") == true, "\(fixture.name): \(fallback)")
                    XCTAssertFalse(timeline.contains("source.unavailable"), fixture.name)
                    print("\(fixture.name) \(fallback.joined())")
                    try await runtime.setHold(true)
                    try await wait("\(fixture.name) Hold") { await runtime.snapshot().audienceAvailable }
                    try await runtime.setHold(false)
                    try await wait("\(fixture.name) Resume") { await runtime.snapshot().audienceAvailable }
                    let resumed = await runtime.diagnosticStatus()
                    XCTAssertEqual(resumed["audienceVideoToolbox"] as? Bool, false, fixture.name)
                }
                let monitored = await runtime.snapshot()
                await runtime.stopSharing()
                try await wait("\(fixture.name) monitoring after Stop") { await runtime.snapshot().lastFrameAt != monitored.lastFrameAt }
                let stoppedPIDs = await runtime.processIDs()
                XCTAssertEqual(stoppedPIDs, privatePIDs, fixture.name)
                await runtime.shutdown()
                for pid in livePIDs + finalLivePIDs + stoppedPIDs { XCTAssertNotEqual(kill(pid, 0), 0) }
                let decoder = startsDirect ? "direct" : fallsBack ? "software fallback" : "software default"
                print("\(fixture.name) initial \(decoder), decoded \(video.count) video frames and \(frames.count - video.count) audio frames")
            } catch {
                print("\(fixture.name) diagnostics \(await runtime.diagnosticStatus())")
                await runtime.shutdown()
                throw error
            }
            sender.stop(timeout: 0)
            XCTAssertNotEqual(kill(senderPID, 0), 0)
        }
        server.stop(timeout: 0)
        XCTAssertNotEqual(kill(serverPID, 0), 0)
    }

    private func makeChangingFixture(_ generator: URL, output: URL, in directory: URL) async throws {
        // The concat demuxer repeats each segment's SPS in-band and keeps the video and audio timestamps.
        let input = directory.appendingPathComponent("changing.txt")
        let segments = String(repeating: "file 'h264-709.mkv'\n", count: 7)
            + String(repeating: "file 'h264-untagged.mkv'\n", count: 8)
        try segments.write(to: input, atomically: true, encoding: .utf8)
        try await run(generator, ["-v", "error", "-f", "concat", "-i", input.path, "-map", "0", "-c", "copy", output.path],
                      in: directory)
    }

    private func wait(_ label: String, timeout: Duration = .seconds(12), until condition: () async -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw SetbeamError.runtime("Timed out waiting for \(label).")
    }

    @discardableResult private func run(_ executable: URL, _ arguments: [String], in directory: URL) async throws -> String {
        let process = try ManagedChild(name: executable.lastPathComponent, executable: executable,
                                       arguments: arguments, directory: directory)
        defer { process.stop(timeout: 0) }
        try await wait(executable.lastPathComponent) { !process.isRunning }
        guard process.terminationStatus == 0 else {
            throw SetbeamError.runtime("\(executable.lastPathComponent) failed. \(process.recentError)")
        }
        return process.capturedOutput
    }
}
