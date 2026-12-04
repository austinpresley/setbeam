import Foundation

/// The shape of a viewer's screen as its page reports it, oriented as the device is held.
/// It only offers the operator a matching New screen; it grants nothing and is never logged.
public struct ViewerScreen: Equatable, Sendable {
    public let width: Int
    public let height: Int

    init?(json: Any?) {
        guard let fields = json as? [String: Any],
              let width = ViewerMeasurements.integer(fields["width"], in: 100...16_384),
              let height = ViewerMeasurements.integer(fields["height"], in: 100...16_384) else { return nil }
        self.width = width; self.height = height
    }

    public init(width: Int, height: Int) { self.width = width; self.height = height }
}
