import Foundation
import Network

extension ViewerGateway {
    private struct ChatSnapshot: Encodable {
        let version: String
        let messages: [ChatMessage]
    }

    public var chatMessages: [ChatMessage] { lock.withLock { session?.state != .stopped ? chat.messages(for: 0) : [] } }
    public func chatFrame(id: Int) -> Data? { lock.withLock { session?.state != .stopped ? chat.frame(id) : nil } }
    // Operator capture also requires the Mac's outgoing decoder to have a current picture.
    public func setChatFramePermission(_ allowed: Bool) { lock.withLock { chatFramesAllowed = allowed && session?.state == .live } }
    public func postChat(text: String, replyTo: Int?, frame: Data?, revision: Int, token: String, name: String, color: PointerColor, requestID: String) throws {
        let prepared = try frame.map(SessionChat.sanitizedFrame)
        try lock.withLock {
            guard let session, session.token == token, session.state != .stopped else { throw SetbeamError.unavailable("Sharing ended. Start sharing before sending a message.") }
            if chat.receipt(author: 0, requestID: requestID) != nil { return }
            if prepared != nil { try checkChatFrame(revision: revision, local: true) }
            try chat.post(author: ChatAuthor(number: 0, name: ViewerHealth.viewerName(SessionChat.clean(name)) ?? "DigiTech", color: color),
                          text: text, replyTo: replyTo, frame: prepared, requestID: requestID, now: Date(), sampleFrame: session.sample && prepared != nil)
        }
    }
    public func likeChat(id: Int, liked: Bool, token: String) throws {
        try lock.withLock {
            guard let session, session.token == token, session.state != .stopped else { throw SetbeamError.unavailable("Sharing ended.") }
            try chat.like(id: id, author: 0, liked: liked, now: Date())
        }
    }
    public func reactChat(id: Int, reaction: ChatReaction?, token: String) throws {
        try lock.withLock {
            guard let session, session.token == token, session.state != .stopped else { throw SetbeamError.unavailable("Sharing ended.") }
            try chat.react(id: id, author: 0, reaction: reaction, now: Date())
        }
    }
    public func removeChat(id: Int, token: String) {
        lock.withLock {
            guard session?.token == token, session?.state != .stopped else { return }
            chat.remove(id)
        }
    }
    private func checkChatFrame(revision: Int, local: Bool) throws {
        guard let session, session.state == .live, session.revision == revision,
              !local || chatFramesAllowed else { throw ChatDraftError.frameStale }
    }

    func respondChat(_ connection: NWConnection, method: String, suffix: String, headers: [String: String], body: Data, token: String) {
        let pass = ViewerAccessLedger.validPass(headers["x-setbeam-pass"])
        guard let host = headers["host"], headers["origin"].map({ $0 == "http://" + host }) ?? (method == "GET"),
              method == "GET" || headers["content-type"]?.lowercased().hasPrefix("application/json") == true else {
            send(connection, code: 403, mime: "text/plain", body: Data()); return
        }
        do {
            // Authenticate before parsing user content or decoding a submitted image.
            let number = lock.withLock { () -> Int? in
                guard session?.token == token, session?.state != .stopped, let pass,
                      let record = ledger.record(pass), record.admission == .admitted else { return nil }
                return record.number
            }
            guard let number else { send(connection, code: 403, mime: "text/plain", body: Data()); return }
            if method == "GET" {
                let reply: (Int, String, Data) = lock.withLock {
                    guard session?.token == token, session?.state != .stopped, let pass, ledger.record(pass)?.admission == .admitted else { return (403, "text/plain", Data()) }
                    if suffix == "chat" {
                        do {
                            let reply: Data
                            if let previous = headers["x-setbeam-chat-version"] {
                                let version = chatVersion(token: token, pass: pass)
                                if previous == version { return (200, "application/json", Data("null".utf8)) }
                                reply = try JSONEncoder().encode(ChatSnapshot(version: version, messages: chat.messages(for: number)))
                            } else {
                                reply = try JSONEncoder().encode(chat.messages(for: number))
                            }
                            return (200, "application/json", reply)
                        } catch { return (500, "text/plain", Data()) }
                    }
                    if suffix.hasPrefix("chat/frame/"), let id = Int(suffix.dropFirst("chat/frame/".count)), let frame = chat.frame(id) { return (200, "image/jpeg", frame) }
                    return (404, "text/plain", Data())
                }
                send(connection, code: reply.0, mime: reply.1, body: reply.2); return
            }
            guard suffix == "chat", let data = try JSONSerialization.jsonObject(with: body) as? [String: Any] else { throw SetbeamError.invalidSource("This message could not be read.") }
            let action = data["action"] as? String
            let requestID = data["requestID"] as? String ?? ""
            let revision = data["revision"] as? Int ?? -1
            let known = try lock.withLock {
                try checkChatAccess(token: token, pass: pass, number: number)
                let id = chat.receipt(author: number, requestID: requestID)
                if action == "post", id == nil, data["frame"] != nil {
                    try checkChatFrame(revision: revision, local: false)
                }
                return id
            }
            if action == "receipt" || (action == "post" && known != nil) {
                sendJSON(connection, chatReceipt(known)); return
            }
            let rawFrame: Data?
            if action == "post", data["frame"] != nil {
                guard let encoded = data["frame"] as? String, let decoded = Data(base64Encoded: encoded),
                      decoded.count <= SessionChat.maxFrameBytes else { throw SetbeamError.invalidSource("Capture a smaller frame.") }
                rawFrame = try SessionChat.sanitizedFrame(decoded)
            } else { rawFrame = nil }
            let id: Int? = try lock.withLock {
                let record = try checkChatAccess(token: token, pass: pass, number: number)
                if action == "like", let id = data["id"] as? Int, let liked = data["liked"] as? Bool {
                    try chat.like(id: id, author: number, liked: liked, now: Date())
                } else if action == "react", let id = data["id"] as? Int {
                    let reaction: ChatReaction?
                    if let raw = data["reaction"] as? String, let value = ChatReaction(rawValue: raw) { reaction = value }
                    else if data["reaction"] is NSNull { reaction = nil }
                    else { throw SetbeamError.invalidSource("Choose one of the available reactions.") }
                    try chat.react(id: id, author: number, reaction: reaction, now: Date())
                } else if action == "post" {
                    if let known = chat.receipt(author: number, requestID: requestID) { return known }
                    if rawFrame != nil { try checkChatFrame(revision: revision, local: false) }
                    let name = SessionChat.clean(record.name ?? "Viewer \(number)")
                    let replyTo = data["replyTo"] as? Int
                    if let value = data["replyTo"], !(value is NSNull), (replyTo ?? 0) <= 0 {
                        throw ChatDraftError.replyUnavailable
                    }
                    return try chat.post(author: ChatAuthor(number: number, name: name, color: record.color), text: data["text"] as? String ?? "",
                                         replyTo: replyTo, frame: rawFrame, requestID: requestID, now: Date(), sampleFrame: session?.sample == true && rawFrame != nil)
                } else { throw SetbeamError.invalidSource("This chat action is unavailable.") }
                return nil
            }
            sendJSON(connection, id.map { chatReceipt($0) } ?? ["ok": true])
        } catch is ChatAccessEnded {
            send(connection, code: 403, mime: "text/plain", body: Data())
        } catch {
            var object = ["error": error.localizedDescription]
            if let draftError = error as? ChatDraftError { object["code"] = draftError.rawValue }
            send(connection, code: 400, mime: "application/json", body: (try? JSONSerialization.data(withJSONObject: object)) ?? Data())
        }
    }

    private struct ChatAccessEnded: Error {}

    // The caller holds the lock. This validator belongs to one admitted pass and is
    // derived from the stored entries before projecting per-viewer flags or encoding JSON.
    private func chatVersion(token: String, pass: String) -> String {
        var hash = Hasher()
        hash.combine(token)
        hash.combine(pass)
        hash.combine(chat.entries.count)
        for entry in chat.entries {
            hash.combine(entry.id)
            hash.combine(entry.author.number)
            hash.combine(entry.author.name)
            hash.combine(entry.author.color)
            hash.combine(entry.text)
            hash.combine(entry.sentAt)
            hash.combine(entry.replyTo)
            hash.combine(entry.frame != nil)
            hash.combine(entry.hadFrame)
            hash.combine(entry.sampleFrame)
            hash.combine(entry.reactions)
        }
        return "1-" + String(UInt(bitPattern: hash.finalize()), radix: 16)
    }

    @discardableResult
    private func checkChatAccess(token: String, pass: String?, number: Int) throws -> ViewerAccessLedger.Record {
        guard session?.token == token, session?.state != .stopped, let pass,
              let record = ledger.record(pass), record.admission == .admitted,
              record.number == number else { throw ChatAccessEnded() }
        return record
    }

    private func chatReceipt(_ id: Int?) -> [String: Any] {
        ["ok": true, "messageID": id.map { $0 as Any } ?? NSNull()]
    }
}
