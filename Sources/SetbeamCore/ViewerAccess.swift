import Foundation

/// A browser session's place in the optional approval flow.
public enum ViewerAdmission: String, Sendable {
    case pending, admitted, declined, removed
}

/// An individual read-only media credential for one admitted browser session.
public struct ViewerReader: Hashable, Sendable {
    public let user: String
    public let password: String
    public init(user: String, password: String) { self.user = user; self.password = password }
}

/// Server-issued browser-session identity and admission for one viewing link.
///
/// Each tab receives a secret pass from the gateway; client-chosen IDs and names never identify a
/// session. Without approval, every holder of the viewing link is admitted and plays with the
/// shared read credential, as before. With approval, a pending request must be admitted by the
/// operator and then plays only with its own reader, which removal revokes individually.
/// Names are bounded labels, not verified identities.
///
/// The short address is a second, ask-only way in. Requests arriving through it are always pending,
/// whatever the link alone would allow, and only while it is open under approval. Closing it, or
/// turning approval off, declines the requests still waiting; sessions the operator admitted continue.
struct ViewerAccessLedger {
    static let maxRecords = 128, maxPending = 16
    /// Short-address requests leave room in the pending queue for holders of the link.
    static let maxShortAddressPending = 8
    /// Playback updates are stale after this long. Approved access stays visible until revoked.
    static let visibleFor: TimeInterval = 12
    /// An unanswered request lapses after this long without its page asking again.
    static let pendingFor: TimeInterval = 30
    static let requestIDLifetime: TimeInterval = 30

    struct Record {
        let pass: String
        let number: Int
        var name: String?
        var color: PointerColor
        var mobile: Bool
        var local: Bool
        var admission: ViewerAdmission
        let joinedAt: Date
        var admittedAt: Date?
        var lastSeen: Date
        var playbackUpdatedAt: Date?
        var measurements: ViewerMeasurements?
        var screen: ViewerScreen?
        var reader: ViewerReader?
        /// True once this session's media credential is accepted by the media server.
        var mediaReady: Bool
        var playing = false
        var revision = -1
        var health = ViewerHealth.connecting
        /// Asked through the short address rather than the viewing link.
        var shortAddress = false
        /// Retained with the record and usable only briefly after the original Ask.
        var requestID: UUID?
    }
    enum JoinOutcome { case joined(Record), nameRequired, full, closed }

    private(set) var approvalRequired = false
    /// New requests may arrive through the short address. Never true without approval.
    private(set) var shortAddressOpen = false
    private var records: [String: Record] = [:]
    private var nextNumber = 1
    private(set) var identity = UUID()
    private let secret: () -> String

    init(secret: @escaping () -> String = ViewerAccessLedger.randomSecret) { self.secret = secret }

    static func randomSecret() -> String { randomSecret(bytes: 24) }
    static func randomSecret(bytes count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            bytes = Array((UUID().uuidString + UUID().uuidString + UUID().uuidString).utf8.prefix(count))
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
    static func validPass(_ value: Any?) -> String? {
        guard let value = value as? String, value.count == 48, value.allSatisfy({ $0.isHexDigit && $0.isASCII }) else { return nil }
        return value
    }

    func record(_ pass: String) -> Record? { records[pass] }
    func record(_ pass: String, now: Date) -> Record? {
        guard let record = records[pass], record.admission != .pending || now.timeIntervalSince(record.lastSeen) < Self.pendingFor
        else { return nil }
        return record
    }
    func record(number: Int) -> Record? { records.values.first { $0.number == number } }

    /// Resumes a known pass or creates one. A known declined or removed pass stays refused;
    /// a new request under approval needs a name, the viewer's explicit request, and the
    /// operator's decision. A saved name sent without `asking` never starts a request.
    /// A new request through the short address also needs it open, and has its own pending bound.
    mutating func join(pass: String?, name: String?, asking: Bool = false, color: PointerColor?, mobile: Bool, local: Bool,
                       shortAddress: Bool = false, requestID: UUID? = nil, now: Date) -> JoinOutcome {
        prune(now: now)
        if let pass, var record = records[pass] {
            record.lastSeen = now; record.mobile = mobile; record.local = local
            // Resuming a pass starts a fresh media connection.
            record.measurements = nil
            if !approvalRequired, let name { record.name = name }
            if let color { record.color = color }
            records[pass] = record
            return .joined(record)
        }
        if shortAddress, !shortAddressOpen || !approvalRequired { return .closed }
        if approvalRequired, name == nil || !asking { return .nameRequired }
        let explicitRequestID = asking && name != nil ? requestID : nil
        if let explicitRequestID, let existing = records.values.first(where: {
            $0.requestID == explicitRequestID && $0.shortAddress == shortAddress &&
                now.timeIntervalSince($0.joinedAt) < Self.requestIDLifetime
        }) {
            return .joined(existing)
        }
        if approvalRequired, records.values.filter({ $0.admission == .pending }).count >= Self.maxPending { return .full }
        if shortAddress, records.values.filter({ $0.shortAddress && $0.admission == .pending }).count >= Self.maxShortAddressPending { return .full }
        if records.count >= Self.maxRecords {
            // An approved reader may keep receiving media without heartbeats. Never evict its
            // identity and removal action to make room for a new request.
            guard let oldest = records.values.filter({
                $0.admission != .pending && !(approvalRequired && $0.admission == .admitted) &&
                    now.timeIntervalSince($0.lastSeen) >= Self.visibleFor
            })
                .min(by: { $0.lastSeen < $1.lastSeen }) else { return .full }
            records.removeValue(forKey: oldest.pass)
        }
        let number = nextNumber; nextNumber += 1
        let record = Record(pass: secret(), number: number, name: name, color: color ?? .fallback(for: number), mobile: mobile, local: local,
                            admission: approvalRequired ? .pending : .admitted, joinedAt: now,
                            admittedAt: approvalRequired ? nil : now, lastSeen: now,
                            reader: nil, mediaReady: !approvalRequired, shortAddress: shortAddress, requestID: explicitRequestID)
        records[record.pass] = record
        return .joined(record)
    }

    /// Records playback observations for a known pass. Names change only without approval,
    /// so an admitted request cannot rename itself after the operator's decision. Under approval,
    /// a session admitted unnamed before approval may set its first label, as with `setName`.
    /// A color is a label too, so a session may change it at any time, including under approval.
    mutating func heartbeat(_ pass: String, playing: Bool, health: ViewerHealth, revision: Int, name: String??, color: PointerColor? = nil,
                            mobile: Bool, local: Bool, now: Date, measurements: ViewerMeasurements? = nil, screen: ViewerScreen? = nil) -> Record? {
        prune(now: now)
        guard var record = records[pass] else { return nil }
        record.lastSeen = now; record.mobile = mobile; record.local = local
        if let color { record.color = color }
        if record.admission == .admitted {
            record.screen = screen
            record.playing = playing; record.health = health; record.revision = revision
            record.playbackUpdatedAt = now
            record.measurements = record.mediaReady ? measurements : nil
        }
        if let name, !approvalRequired || (record.name == nil && name != nil) { record.name = name }
        records[pass] = record
        return record
    }
    mutating func setColor(_ pass: String, _ color: PointerColor) { records[pass]?.color = color }
    /// Under approval an admitted name is fixed; a session admitted unnamed before approval may set its first label.
    mutating func setName(_ pass: String, _ name: String) {
        if !approvalRequired || records[pass]?.name == nil { records[pass]?.name = name }
    }

    @discardableResult mutating func approve(number: Int, now: Date = Date()) -> Bool {
        prune(now: now)
        guard let pass = record(number: number)?.pass, records[pass]?.admission == .pending else { return false }
        records[pass]?.admission = .admitted
        records[pass]?.admittedAt = now
        assignReader(pass)
        return true
    }
    @discardableResult mutating func decline(number: Int, now: Date = Date()) -> Bool {
        prune(now: now)
        guard let pass = record(number: number)?.pass, records[pass]?.admission == .pending else { return false }
        records[pass]?.admission = .declined
        return true
    }
    /// Individual removal is enforceable only when approval is on; otherwise the link itself admits.
    @discardableResult mutating func remove(number: Int) -> Bool {
        guard approvalRequired, let pass = record(number: number)?.pass, records[pass]?.admission == .admitted else { return false }
        records[pass]?.admission = .removed
        records[pass]?.reader = nil; records[pass]?.mediaReady = false; records[pass]?.playing = false
        return true
    }

    /// Turning approval on moves already-admitted sessions to their own readers; turning it off
    /// admits waiting requests with the link's shared credential. Refusals stay refused. Requests
    /// from the short address never had the link, so turning approval off declines them instead.
    mutating func setApproval(_ required: Bool, now: Date = Date()) {
        prune(now: now)
        guard required != approvalRequired else { return }
        if !required { setShortAddress(open: false, now: now) }
        approvalRequired = required
        for pass in Array(records.keys) {
            guard let record = records[pass] else { continue }
            if required, record.admission == .admitted, record.reader == nil { assignReader(pass) }
            if !required, record.admission == .pending {
                records[pass]?.admission = .admitted
                records[pass]?.admittedAt = now
                records[pass]?.mediaReady = true
            }
        }
    }
    /// Opens or closes the short address for new requests. Closing declines its waiting requests.
    mutating func setShortAddress(open: Bool, now: Date = Date()) {
        prune(now: now)
        shortAddressOpen = open && approvalRequired
        guard !shortAddressOpen else { return }
        for (pass, record) in records where record.shortAddress && record.admission == .pending { records[pass]?.admission = .declined }
    }
    private mutating func assignReader(_ pass: String) {
        guard approvalRequired, let number = records[pass]?.number else { records[pass]?.mediaReady = true; return }
        let reader = ViewerReader(user: "viewer\(number)x\(secret().prefix(8))", password: secret())
        records[pass]?.reader = reader
        records[pass]?.mediaReady = false
        records[pass]?.measurements = nil
    }

    /// Readers the media server must accept now.
    var readers: Set<ViewerReader> {
        Set(records.values.compactMap { $0.admission == .admitted ? $0.reader : nil })
    }
    /// Marks admitted sessions whose reader the media server has accepted.
    mutating func confirm(readers applied: Set<ViewerReader>) -> Bool {
        var changed = false
        for (pass, record) in records where record.admission == .admitted && !record.mediaReady {
            if let reader = record.reader, applied.contains(reader) { records[pass]?.mediaReady = true; changed = true }
        }
        return changed
    }

    mutating func clearMeasurements() {
        for pass in records.keys { records[pass]?.measurements = nil }
    }

    func activity(session: ViewerSession?, now: Date) -> [ViewerActivity] {
        records.values.filter { record in
            let age = now.timeIntervalSince(record.lastSeen)
            switch record.admission {
            case .pending: return age < Self.pendingFor
            case .admitted: return approvalRequired || age < Self.visibleFor
            case .declined, .removed: return false
            }
        }
            .map { record in
                let age = now.timeIntervalSince(record.lastSeen)
                let admitted = record.admission == .admitted
                let playbackAge = record.playbackUpdatedAt.map { now.timeIntervalSince($0) }
                let currentRevision = record.revision == session?.revision
                let playing = admitted && record.playing && currentRevision && session?.state == .live
                    && (playbackAge ?? .infinity) < ViewerHealth.freshFor
                let health = admitted ? ViewerHealth.observed(record.health, playing: record.playing, revision: record.revision,
                    session: session, age: playbackAge ?? age) : .connecting
                let measurements = record.measurements.flatMap { sample in
                    let sampleAge = now.timeIntervalSince(sample.sampledAt)
                    return playing && record.mediaReady && health.canShowMeasurements
                        && (0..<ViewerMeasurements.freshFor).contains(sampleAge) ? sample : nil
                }
                return ViewerActivity(id: "viewer-\(record.number)", label: record.mobile ? "Phone / tablet browser" : "Desktop browser",
                    playing: playing,
                    onThisMac: record.local, revision: record.revision, lastSeen: record.lastSeen, number: record.number, name: record.name,
                    health: health,
                    admission: record.admission, color: record.color, joinedAt: record.joinedAt, shortAddress: record.shortAddress,
                    updatesMissing: admitted && age >= Self.visibleFor, mobile: record.mobile,
                    admittedAt: record.admittedAt, playbackUpdatedAt: currentRevision ? record.playbackUpdatedAt : nil,
                    measurements: measurements, screen: admitted ? record.screen : nil, ledgerIdentity: identity)
            }.sorted { $0.number < $1.number }
    }

    private mutating func prune(now: Date) {
        // Turning approval off resolves every pending request.
        guard approvalRequired else { return }
        for (pass, record) in records where record.admission == .pending && now.timeIntervalSince(record.lastSeen) >= Self.pendingFor {
            records.removeValue(forKey: pass)
        }
    }
    func matches(_ viewer: ViewerActivity) -> Bool {
        viewer.ledgerIdentity == identity && record(number: viewer.number)?.joinedAt == viewer.joinedAt
    }
    /// A new viewing link starts a new numbering; the approval choice stays. The short address
    /// closes with the link, and its owner opens it again for the new one.
    mutating func reset() { records.removeAll(); nextNumber = 1; shortAddressOpen = false; identity = UUID() }
}
