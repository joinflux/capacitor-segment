import Foundation
import Segment

/// Wraps the Analytics-Swift client. It is not named `Segment` because that is
/// the name of the Analytics-Swift module.
@objc public class SegmentClient: NSObject {
    private var analytics: Analytics?

    @objc public func initialize(key: String, trackLifecycle: Bool) {
        let configuration = Configuration(writeKey: key)
            .setTrackedApplicationLifecycleEvents(trackLifecycle ? .all : .none)
        analytics = Analytics(configuration: configuration)
    }

    @objc public func identify(userId: String, traits: [String: Any]) {
        analytics?.identify(userId: userId, traits: traits)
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
