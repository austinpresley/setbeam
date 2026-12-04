import XCTest
@testable import SetbeamCore

final class VirtualScreenTests: XCTestCase {
    func testPresetsKeepTheirShapeAndFitDisplayCaptureWithoutScaling() {
        for preset in VirtualScreenPreset.allCases {
            for orientation in VirtualScreenOrientation.allCases {
                let spec = preset.spec(orientation)
                XCTAssertEqual(orientation == .portrait, spec.pixelHeight > spec.pixelWidth, "\(preset) \(orientation)")
                XCTAssertTrue(spec.pixelWidth * spec.pixelHeight <= VirtualScreenSpec.maxPixels)
                // Retina modes must halve into whole points.
                if spec.hiDPI { XCTAssertEqual(spec.pixelWidth % 2 + spec.pixelHeight % 2, 0) }
                // Display capture bounds pictures to 3840 by 2160 in either direction it is shown.
                let fitted = MacDisplay.dimensions(width: spec.pixelWidth, height: spec.pixelHeight)
                if orientation == .landscape { XCTAssertEqual(fitted.0, spec.pixelWidth); XCTAssertEqual(fitted.1, spec.pixelHeight) }
            }
        }
        XCTAssertEqual(VirtualScreenPreset.iPad11.spec(.landscape).summary, "2360 × 1640 · Retina")
        XCTAssertEqual(VirtualScreenPreset.tv.spec(.landscape).summary, "1920 × 1080")
        XCTAssertEqual(VirtualScreenPreset.iPad11.spec(.landscape).systemName, "iPad 11″ (Setbeam)")
    }

    func testEachPresetAndOrientationHasItsOwnStableIdentity() {
        var identities = Set<[UInt32]>()
        for preset in VirtualScreenPreset.allCases {
            for orientation in VirtualScreenOrientation.allCases {
                let spec = preset.spec(orientation)
                XCTAssertEqual(spec, preset.spec(orientation))
                XCTAssertTrue(identities.insert([spec.productID, spec.serial]).inserted)
            }
        }
        let custom = try! VirtualScreenSpec.custom(width: 2000, height: 1200, hiDPI: true)
        XCTAssertTrue(identities.insert([custom.productID, custom.serial]).inserted)
        XCTAssertNotEqual(try! VirtualScreenSpec.custom(width: 2000, height: 1200, hiDPI: false).productID, custom.productID)
        XCTAssertEqual(try! VirtualScreenSpec.custom(width: 2000, height: 1200, hiDPI: true), custom)
    }

    func testCustomSizesStayWithinCaptureLimits() throws {
        XCTAssertThrowsError(try VirtualScreenSpec.custom(width: 300, height: 1000, hiDPI: false))
        XCTAssertThrowsError(try VirtualScreenSpec.custom(width: 3840, height: 3840, hiDPI: false))
        let odd = try VirtualScreenSpec.custom(width: 2753, height: 2065, hiDPI: true)
        XCTAssertEqual([odd.pixelWidth, odd.pixelHeight], [2752, 2064])
        XCTAssertEqual(try VirtualScreenSpec.custom(width: 1080, height: 1920, hiDPI: false).orientation, .portrait)
    }

    func testViewerScreensMatchTheNearestPresetOnly() {
        // iPad Air 11″ reports 820 × 1180 points in portrait.
        XCTAssertTrue(VirtualScreenPreset.matching(width: 820, height: 1180)! == (.iPad11, .portrait))
        XCTAssertTrue(VirtualScreenPreset.matching(width: 1366, height: 1024)! == (.iPad13, .landscape))
        XCTAssertTrue(VirtualScreenPreset.matching(width: 393, height: 852)! == (.iPhone, .portrait))
        XCTAssertTrue(VirtualScreenPreset.matching(width: 1920, height: 1080)! == (.tv, .landscape))
        XCTAssertNil(VirtualScreenPreset.matching(width: 1000, height: 1000))
        XCTAssertNil(VirtualScreenPreset.matching(width: 0, height: 10))
    }

    func testViewerScreensBecomeAPresetOrTheirOwnShape() {
        XCTAssertEqual(VirtualScreenSpec.matching(ViewerScreen(width: 820, height: 1180)), VirtualScreenPreset.iPad11.spec(.portrait))
        let square = VirtualScreenSpec.matching(ViewerScreen(width: 1000, height: 1000))
        XCTAssertEqual(square.map { [$0.pixelWidth, $0.pixelHeight] }, [2000, 2000])
        XCTAssertEqual(square?.hiDPI, true)
        let wide = VirtualScreenSpec.matching(ViewerScreen(width: 3440, height: 1440))
        XCTAssertEqual(wide.map { [$0.pixelWidth, $0.pixelHeight] }, [3440, 1440])
        XCTAssertEqual(wide?.hiDPI, false)
        XCTAssertNil(VirtualScreenSpec.matching(ViewerScreen(width: 6000, height: 3000)))
    }
}
