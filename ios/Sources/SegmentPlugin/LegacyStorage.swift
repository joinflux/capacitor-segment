import Foundation
import Segment

/// Carries state over from Analytics-iOS, which plugin 8.x and earlier used.
/// Analytics-iOS kept it as files in Application Support, JSON in 4.x and plist
/// before that. Analytics-Swift never reads them, so without this the first
/// launch on 9.x would start a new anonymousId and drop any events that were
/// still queued. The user it knew is not carried over: the app identifies the
/// user again once it has verified them.
enum LegacyStorage {
    private static let anonymousIdFile = "segment.anonymousId"
    private static let userIdFile = "segmentio.userId"
    private static let traitsFile = "segmentio.traits.plist"
    private static let queueFile = "segmentio.queue.plist"
    /// Analytics-iOS sent at most 100 events per batch.
    private static let batchSize = 100
    /// Delay before the first retry of a batch Segment hasn't accepted. It
    /// doubles on each retry, up to `maxRetryDelay`.
    private static let firstRetryDelay: TimeInterval = 5
    private static let maxRetryDelay: TimeInterval = 300
    /// Retries per launch. A batch still undelivered after these stays on
    /// disk for the next launch.
    private static let maxRetries = 10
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

    /// Returns the anonymousId Analytics-iOS used, or nil when there is none or
    /// it can't be read yet (for example before the device's first unlock). It
    /// leaves the file in place: `discardAnonymousId(savedAs:)` removes it once
    /// Analytics-Swift has the ID.
    static func anonymousId() -> String? {
        string(anonymousIdFile)
    }

    /// Removes the anonymousId Analytics-iOS kept once Analytics-Swift has
    /// taken it over. The file stays when it can't be read, so a launch before
    /// the device's first unlock doesn't lose it, and when Analytics-Swift
    /// holds a different ID, so nothing is deleted that it hasn't saved.
    static func discardAnonymousId(savedAs current: String) {
        guard let legacy = anonymousId(), legacy == current else {
            return
        }
        remove(anonymousIdFile)
    }

    /// Deletes the user and traits Analytics-iOS kept, without identifying
    /// them. Sending them would update the user's profile before the app has
    /// verified who is signed in, for example when the user cancels a
    /// biometric prompt. The app identifies the user itself after sign-in, and
    /// the anonymousId carried over links the events from before then.
    static func discardUser() {
        remove(userIdFile)
        remove(traitsFile)
    }

    /// Sends the events Analytics-iOS queued but never delivered, in the batch
    /// format it used. A batch Segment hasn't accepted is retried in the same
    /// launch with backoff, as Analytics-iOS did, so events from before the
    /// upgrade go out once the network is back without restarting the app.
    /// Events still undelivered after `maxRetries` stay on disk for the next
    /// launch. Segment drops duplicates by messageId if a batch is sent twice.
    static func flushQueue(writeKey: String) {
        guard let events = read(queueFile) as? [[String: Any]] else {
            return
        }
        send(events, writeKey: writeKey, retries: 0)
    }

    private static func retryDelay(after retries: Int) -> TimeInterval {
        min(firstRetryDelay * pow(2, Double(retries)), maxRetryDelay)
    }

    private static func send(_ events: [[String: Any]], writeKey: String, retries: Int) {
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
            send(rest, writeKey: writeKey, retries: retries)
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
                guard retries < LegacyStorage.maxRetries else {
                    return
                }
                let delay = LegacyStorage.retryDelay(after: retries)
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay) {
                    LegacyStorage.send(events, writeKey: writeKey, retries: retries + 1)
                }
                return
            }
            LegacyStorage.write(rest)
            LegacyStorage.send(rest, writeKey: writeKey, retries: 0)
        }.resume()
    }
}

/// Reuses the anonymousId Analytics-iOS kept when Analytics-Swift asks for one
/// while it starts up, which it only does when it has none stored. After
/// `finishMigration()` it always makes a new ID, so `reset()` never brings the
/// old one back.
final class LegacyAnonymousId: AnonymousIdGenerator {
    private var migrating = true

    func newAnonymousId() -> String {
        if migrating, let legacy = LegacyStorage.anonymousId() {
            return legacy
        }
        return UUID().uuidString
    }

    func finishMigration() {
        migrating = false
    }
}
