import Foundation
import Segment

/// Wraps the Analytics-Swift client. It is not named `Segment` because that is
/// the name of the Analytics-Swift module.
@objc public class SegmentClient: NSObject {
    /// The lifecycle events Analytics-iOS sent. Analytics-Swift's `.all` also
    /// sends "Application Foregrounded".
    private static let lifecycleEvents: TrackedLifecycleEvent = [
        .applicationInstalled,
        .applicationUpdated,
        .applicationOpened,
        .applicationBackgrounded
    ]

    private var analytics: Analytics?

    @objc public func initialize(key: String, trackLifecycle: Bool) {
        let anonymousIds = LegacyAnonymousId()
        let configuration = Configuration(writeKey: key)
            .setTrackedApplicationLifecycleEvents(trackLifecycle ? Self.lifecycleEvents : .none)
            .anonymousIdGenerator(anonymousIds)
        let analytics = Analytics(configuration: configuration)
        // Read the ID before finishing the migration, in case Analytics-Swift
        // only asks the generator for it on first use.
        let anonymousId = analytics.anonymousId
        anonymousIds.finishMigration()
        LegacyStorage.discardAnonymousId(savedAs: anonymousId)
        LegacyStorage.discardUser()
        LegacyStorage.flushQueue(writeKey: key)
        self.analytics = analytics
    }

    /// Analytics-Swift replaces the stored traits on identify, where
    /// Analytics-iOS merged them, so merge here to keep sending the full set.
    @objc public func identify(userId: String, traits: [String: Any]) {
        guard let analytics = analytics else {
            return
        }
        let merged = (analytics.traits() ?? [:]).merging(traits) { _, new in new }
        analytics.identify(userId: userId, traits: merged)
    }

    @objc public func track(eventName: String, properties: [String: Any]) {
        analytics?.track(name: eventName, properties: properties)
    }

    @objc public func page(pathname: String) {
        analytics?.screen(title: pathname)
    }

    @objc public func reset() {
        analytics?.reset()
    }
}
