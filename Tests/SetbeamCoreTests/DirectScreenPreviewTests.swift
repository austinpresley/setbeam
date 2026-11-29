import CoreMedia
import IOSurface
import XCTest
@testable import SetbeamCore

final class DirectScreenPreviewTests: XCTestCase {
    func testCopyPreservesPaddedPlanesAndTimingWithRelayDisplayMetadata() throws {
        let input = try pixel(width: 34, format: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        CVBufferSetAttachment(input, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(input, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(input, kCVImageBufferCleanApertureKey, [kCVImageBufferCleanApertureWidthKey: 16] as CFDictionary, .shouldPropagate)
        CVBufferSetAttachment(input, kCVImageBufferPixelAspectRatioKey, [kCVImageBufferPixelAspectRatioHorizontalSpacingKey: 2,
            kCVImageBufferPixelAspectRatioVerticalSpacingKey: 1] as CFDictionary, .shouldPropagate)
        let preview = DirectScreenPreview(), generation = UUID()
        preview.begin(generation)
        submit(input, to: preview, generation: generation)
        let frame = try XCTUnwrap(preview.snapshot.frame)
        let copy = frame.pixelBuffer
        XCTAssertNotEqual(surfaceID(copy), surfaceID(input))
        XCTAssertEqual(planes(copy), planes(input))
        XCTAssertEqual(CVPixelBufferGetPixelFormatType(copy), CVPixelBufferGetPixelFormatType(input))
        XCTAssertEqual(CVBufferCopyAttachment(copy, kCVImageBufferYCbCrMatrixKey, nil) as? String, kCVImageBufferYCbCrMatrix_ITU_R_601_4 as String)
        XCTAssertNil(CVBufferCopyAttachment(copy, kCVImageBufferColorPrimariesKey, nil))
        XCTAssertNil(CVBufferCopyAttachment(copy, kCVImageBufferCleanApertureKey, nil))
        var description: CMVideoFormatDescription?
        XCTAssertEqual(CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: copy, formatDescriptionOut: &description), noErr)
        XCTAssertEqual(CMVideoFormatDescriptionGetPresentationDimensions(try XCTUnwrap(description), usePixelAspectRatio: true, useCleanAperture: true),
                       CGSize(width: 34, height: 18))
        XCTAssertEqual(frame.capturePTS, CMTime(value: 3_786_231_456_712, timescale: 1_000_000_000))
        XCTAssertEqual(frame.duration, CMTime(value: 1, timescale: 30))
        XCTAssertEqual(frame.frameRate, 1)
    }

    func testRendererSamplesExhaustOnlyTheCopyPoolAcrossCaptureAndFormatChanges() throws {
        let preview = DirectScreenPreview(), first = UUID(), second = UUID()
        let input = try pixel(width: 34)
        preview.begin(first)
        var held: [CMSampleBuffer] = []
        for _ in 0..<3 {
            try autoreleasepool {
                submit(input, to: preview, generation: first)
                let copy = try XCTUnwrap(preview.snapshot.frame?.pixelBuffer)
                var description: CMVideoFormatDescription?, sample: CMSampleBuffer?
                var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
                XCTAssertEqual(CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: copy, formatDescriptionOut: &description), noErr)
                XCTAssertEqual(CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: copy,
                               formatDescription: try XCTUnwrap(description), sampleTiming: &timing, sampleBufferOut: &sample), noErr)
                held.append(try XCTUnwrap(sample))
            }
        }
        let retained = Set(held.compactMap { $0.imageBuffer.map(surfaceID) })
        XCTAssertEqual(retained.count, 3)
        XCTAssertFalse(retained.contains(surfaceID(input)))
        submit(input, to: preview, generation: first)
        XCTAssertEqual(preview.snapshot.frame?.sequence, 3)

        preview.retire(first)
        preview.begin(second)
        let changed = try pixel(width: 66)
        submit(changed, to: preview, generation: second)
        XCTAssertNil(preview.snapshot.frame, "Renderer-held surfaces count against a replacement format's budget.")
        held.removeFirst()
        submit(changed, to: preview, generation: second)
        XCTAssertEqual(preview.snapshot.frame?.sequence, 4)
        submit(changed, to: preview, generation: second)
        XCTAssertEqual(preview.snapshot.frame?.sequence, 4)
        withExtendedLifetime(held) {}
    }

    func testNewestSubmissionSurvivesCoalescingAndRetirementRejectsLateOffers() async throws {
        let preview = DirectScreenPreview(), retired = UUID(), current = UUID()
        let input = try pixel(width: 34)
        var updates = preview.updates().makeAsyncIterator()
        preview.begin(retired)
        for _ in 0..<30 { autoreleasepool { submit(input, to: preview, generation: retired) } }
        _ = await updates.next()
        XCTAssertEqual(preview.snapshot.frame?.sequence, 30)
        let previousEpoch = preview.snapshot.epoch
        preview.clear(retired)
        XCTAssertNil(preview.snapshot.frame)
        preview.begin(current)
        submit(input, to: preview, generation: retired)
        preview.clear(retired)
        preview.retire(retired)
        XCTAssertNil(preview.snapshot.frame)
        submit(input, to: preview, generation: current)
        _ = await updates.next()
        XCTAssertEqual(preview.snapshot.generation, current)
        XCTAssertGreaterThan(preview.snapshot.epoch, previousEpoch)
        XCTAssertEqual(preview.snapshot.frame?.sequence, 31)
    }

    private func submit(_ input: CVPixelBuffer, to preview: DirectScreenPreview, generation: UUID) {
        preview.submit(input, generation: generation, capturePTS: CMTime(value: 3_786_231_456_712, timescale: 1_000_000_000),
                       duration: CMTime(value: 1, timescale: 30), frameRate: 1)
    }

    private func pixel(width: Int, format: OSType = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) throws -> CVPixelBuffer {
        var pixel: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(nil, width, 18, format, [kCVPixelBufferIOSurfacePropertiesKey: [:],
            kCVPixelBufferBytesPerRowAlignmentKey: 128] as CFDictionary, &pixel), kCVReturnSuccess)
        let result = try XCTUnwrap(pixel)
        CVPixelBufferLockBaseAddress(result, [])
        defer { CVPixelBufferUnlockBaseAddress(result, []) }
        for plane in 0..<2 {
            let stride = CVPixelBufferGetBytesPerRowOfPlane(result, plane), base = CVPixelBufferGetBaseAddressOfPlane(result, plane)!
            for row in 0..<CVPixelBufferGetHeightOfPlane(result, plane) {
                memset(base.advanced(by: row * stride), Int32(20 + row + plane * 20), stride)
            }
        }
        return result
    }

    private func planes(_ pixel: CVPixelBuffer) -> Data {
        CVPixelBufferLockBaseAddress(pixel, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixel, .readOnly) }
        var bytes = Data()
        for plane in 0..<2 {
            let base = CVPixelBufferGetBaseAddressOfPlane(pixel, plane)!.assumingMemoryBound(to: UInt8.self)
            let stride = CVPixelBufferGetBytesPerRowOfPlane(pixel, plane)
            for row in 0..<CVPixelBufferGetHeightOfPlane(pixel, plane) {
                bytes.append(base.advanced(by: row * stride), count: CVPixelBufferGetWidth(pixel))
            }
        }
        return bytes
    }

    private func surfaceID(_ pixel: CVPixelBuffer) -> IOSurfaceID {
        IOSurfaceGetID(CVPixelBufferGetIOSurface(pixel)!.takeUnretainedValue())
    }
}
