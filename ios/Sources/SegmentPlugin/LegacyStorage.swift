import Foundation
import Segment

/// Carries state over from Analytics-iOS, which plugin 8.x and earlier used.
/// Analytics-iOS kept it as files in Application Support, JSON in 4.x and plist
/// before that. Analytics-Swift never reads them, so without this the first
/// launch on 9.x would start a new anonymousId, forget the user and drop any
/// events that were still queued.
enum LegacyStorage {
    private static let anonymousIdFile = "segment.anonymousId"
    private static let userIdFile = "segmentio.userId"
    private static let traitsFile = "segmentio.traits.plist"
    private static let queueFile = "segmentio.queue.plist"
    /// Analytics-iOS sent at most 100 events per batch.
    private static let batchSize = 100
    private static let batchURL = URL(string: "https://api.segment.io/v1/batch")

    private static func url(_ name: String) -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(name)
    }

    private static func read(_ name: String) -> Any? {
        guard let url = url(name), let data = try? Data(contentsOf: url) else {
            return nil
        }
        if let json = try? JSONSerialization.jsonObject(with: data) {
            return json
        }
        return try? PropertyListSerialization.propertyList(from: data, format: nil)
    }

    /// Analytics-iOS wrapped a bare string as `{name: value}` to store it as JSON.
    private static func string(_ name: String) -> String? {
        let value = read(name)
        if let string = value as? String {
            return string
        }
        return (value as? [String: Any])?[name] as? String
    }

    private static func write(_ events: [[String: Any]]) {
        guard let url = url(queueFile), let data = try? JSONSerialization.data(withJSONObject: events) else {
            return
        }
        try? data.write(to: url, options: .atomic)
    }

    private static func remove(_ name: String) {
        guard let url = url(name) else {
            return
        }
        try? FileManager.default.removeItem(at: url)
    }

    /// Returns the anonymousId Analytics-iOS used, and removes it so that a later
    /// `reset()` gets a new one.
    static func takeAnonymousId() -> String? {
        defer { remove(anonymousIdFile) }
        return string(anonymousIdFile)
    }

    /// Identifies the user Analytics-iOS knew, with the traits it kept, when
    /// Analytics-Swift has no user yet.
    static func migrateUser(to analytics: Analytics) {
        defer {
            remove(userIdFile)
            remove(traitsFile)
        }
        guard analytics.userId == nil, let userId = string(userIdFile) else {
            return
        }
        let traits = read(traitsFile) as? [String: Any] ?? [:]
        analytics.identify(userId: userId, traits: traits)
    }

    /// Sends the events Analytics-iOS queued but never delivered, in the batch
    /// format it used. Events Segment hasn't accepted stay on disk for the next
    /// launch. Segment drops duplicates by messageId if a batch is sent twice.
    static func flushQueue(writeKey: String) {
        guard let events = read(queueFile) as? [[String: Any]] else {
            return
        }
        send(events, writeKey: writeKey)
    }

    private static func send(_ events: [[String: Any]], writeKey: String) {
        guard !events.isEmpty, let batchURL = batchURL else {
            remove(queueFile)
            return
        }
        let rest = Array(events.dropFirst(batchSize))
        let body: [String: Any] = [
            "batch": Array(events.prefix(batchSize)),
            "sentAt": ISO8601DateFormatter().string(from: Date())
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else {
            // Analytics-iOS also dropped a batch it could not serialise.
            write(rest)
            send(rest, writeKey: writeKey)
            return
        }

        var request = URLRequest(url: batchURL)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let credentials = Data("\(writeKey):".utf8).base64EncodedString()
        request.setValue("Basic \(credentials)", forHTTPHeaderField: "Authorization")

        URLSession.shared.dataTask(with: request) { _, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            // Same rule as Analytics-iOS: retry network errors, 3xx, 429 and 5xx;
            // drop other 4xx responses.
            let retry = error != nil || (300..<400).contains(status) || status == 429 || status >= 500
            if retry {
                LegacyStorage.write(events)
                return
            }
            LegacyStorage.write(rest)
            LegacyStorage.send(rest, writeKey: writeKey)
        }.resume()
    }
}

/// Reuses the anonymousId Analytics-iOS kept, the first time Analytics-Swift
/// asks for one. Analytics-Swift only asks when it has none stored, and on
/// `reset()`.
final class LegacyAnonymousId: AnonymousIdGenerator {
    func newAnonymousId() -> String {
        LegacyStorage.takeAnonymousId() ?? UUID().uuidString
    }
}
