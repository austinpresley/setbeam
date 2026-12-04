import Foundation

/// A display that Setbeam adds to this Mac in the shape of the device viewers watch on.
/// It exists only while Setbeam runs and is captured like any other display.
public enum VirtualScreenOrientation: String, CaseIterable, Sendable {
    case landscape, portrait
}

public enum VirtualScreenPreset: String, CaseIterable, Identifiable, Sendable {
    case iPad11, iPad13, macBook, iPhone, tv

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .iPad11: "iPad 11″"
        case .iPad13: "iPad 13″"
        case .macBook: "MacBook"
        case .iPhone: "iPhone"
        case .tv: "TV"
        }
    }

    /// Landscape backing pixels. iPad 11″ covers iPad, iPad Air 11″ and iPad Pro 11″ within about 1%.
    public var pixels: (width: Int, height: Int) {
        switch self {
        case .iPad11: (2360, 1640)
        case .iPad13: (2752, 2064)
        case .macBook: (3024, 1964)
        case .iPhone: (2560, 1180)
        case .tv: (1920, 1080)
        }
    }

    public var hiDPI: Bool { self != .tv }

    /// Pixel density used for the reported physical size, which macOS uses for its default scaling.
    var pixelsPerInch: Double {
        switch self {
        case .iPad11, .iPad13: 264
        case .macBook: 254
        case .iPhone: 460
        case .tv: 46
        }
    }

    public func spec(_ orientation: VirtualScreenOrientation) -> VirtualScreenSpec {
        let (w, h) = pixels
        let portrait = orientation == .portrait
        let index = UInt32(Self.allCases.firstIndex(of: self)! + 1)
        return VirtualScreenSpec(name: name, preset: self, orientation: orientation,
                                 pixelWidth: portrait ? h : w, pixelHeight: portrait ? w : h, hiDPI: hiDPI,
                                 productID: 0x1000 + index, serial: portrait ? 2 : 1, pixelsPerInch: pixelsPerInch)
    }

    /// The preset whose shape matches a viewer's reported screen within 2%, in either orientation.
    public static func matching(width: Int, height: Int) -> (VirtualScreenPreset, VirtualScreenOrientation)? {
        guard width > 0, height > 0 else { return nil }
        let ratio = Double(max(width, height)) / Double(min(width, height))
        let orientation: VirtualScreenOrientation = height > width ? .portrait : .landscape
        let best = allCases.min { abs($0.ratio - ratio) < abs($1.ratio - ratio) }!
        return abs(best.ratio - ratio) / ratio <= 0.02 ? (best, orientation) : nil
    }

    var ratio: Double { Double(pixels.width) / Double(pixels.height) }
}

public struct VirtualScreenSpec: Equatable, Hashable, Sendable {
    /// Setbeam's vendor number for its own displays. With the product and serial it fixes the
    /// display UUID, so the same preset keeps its identity, saved setup and arrangement.
    public static let vendorID: UInt32 = 0x5342

    public let name: String
    public let preset: VirtualScreenPreset?
    public let orientation: VirtualScreenOrientation
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let hiDPI: Bool
    public let productID: UInt32
    public let serial: UInt32
    let pixelsPerInch: Double

    /// The name macOS shows, including in the green-button Move to menu.
    public var systemName: String { "\(name) (Setbeam)" }

    public var sizeInMillimeters: (width: Double, height: Double) {
        (Double(pixelWidth) / pixelsPerInch * 25.4, Double(pixelHeight) / pixelsPerInch * 25.4)
    }

    public var summary: String { "\(pixelWidth) × \(pixelHeight)\(hiDPI ? " · Retina" : "")" }

    public static let customRange = 480...3840
    /// The largest picture display capture keeps without scaling.
    public static let maxPixels = 3840 * 2160

    /// A size typed by the operator. Each side is 480 to 3840 pixels, the area fits display
    /// capture without scaling, and a Retina size is even so it halves into whole points.
    public static func custom(width: Int, height: Int, hiDPI: Bool) throws -> VirtualScreenSpec {
        guard customRange.contains(width), customRange.contains(height) else {
            throw SetbeamError.unavailable("Use a width and height from 480 to 3840 pixels.")
        }
        guard width * height <= maxPixels else {
            throw SetbeamError.unavailable("Use at most 3840 × 2160 pixels in total.")
        }
        let w = hiDPI ? width / 2 * 2 : width, h = hiDPI ? height / 2 * 2 : height
        // One identity per size and density, distinct from every preset's product number.
        return VirtualScreenSpec(name: "\(w) × \(h)", preset: nil, orientation: h > w ? .portrait : .landscape,
                                 pixelWidth: w, pixelHeight: h, hiDPI: hiDPI,
                                 productID: hiDPI ? 0x1F02 : 0x1F01, serial: UInt32(w) << 16 | UInt32(h),
                                 pixelsPerInch: hiDPI ? 220 : 110)
    }
}

extension VirtualScreenSpec {
    /// A screen in the shape a viewer reported: the matching preset, otherwise a Retina screen
    /// of the reported size, otherwise that size at standard density when Retina would be too large.
    public static func matching(_ screen: ViewerScreen) -> VirtualScreenSpec? {
        if let (preset, orientation) = VirtualScreenPreset.matching(width: screen.width, height: screen.height) {
            return preset.spec(orientation)
        }
        return (try? custom(width: screen.width * 2, height: screen.height * 2, hiDPI: true))
            ?? (try? custom(width: screen.width, height: screen.height, hiDPI: false))
    }
}
