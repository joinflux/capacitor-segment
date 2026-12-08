import Foundation
import Capacitor

@objc(SegmentPlugin)
public class SegmentPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "SegmentPlugin"
    public let jsName = "Segment"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "initialize", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "identify", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "track", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "page", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "reset", returnType: CAPPluginReturnPromise)
    ]

    // Static, as on Android: Capacitor creates a plugin instance per bridge, and
    // a second Analytics with the same write key is a fatalError in
    // Analytics-Swift.
    private static var initialized = false
    private static let implementation = SegmentClient()

    @objc func initialize(_ call: CAPPluginCall) {
        if Self.initialized {
            call.resolve()
            return
        }
        guard let key = call.getString("key") else {
            call.reject("Write key is required to initialize plugin")
            return
        }
        let trackLifecycle = call.getBool("trackLifecycle", false)
        Self.implementation.initialize(key: key, trackLifecycle: trackLifecycle)
        Self.initialized = true
        call.resolve()
    }

    @objc func identify(_ call: CAPPluginCall) {
        if !Self.initialized {
            call.reject("Segment is not initialized")
            return
        }
        guard let userId = call.getString("userId") else {
            call.reject("User ID is required for 'identify' but not supplied")
            return
        }

        let traits: [String: Any] = call.getObject("traits") ?? [:]
        Self.implementation.identify(userId: userId, traits: traits)
        call.resolve()
    }

    @objc func track(_ call: CAPPluginCall) {
        if !Self.initialized {
            call.reject("Segment is not initialized")
            return
        }
        guard let eventName = call.getString("eventName") else {
            call.reject("Event name is not supplied")
            return
        }

        let properties: [String: Any] = call.getObject("properties") ?? [:]
        Self.implementation.track(eventName: eventName, properties: properties)
        call.resolve()
    }

    @objc func page(_ call: CAPPluginCall) {
        if !Self.initialized {
            call.reject("Segment is not initialized")
            return
        }
        guard let pathname = call.getString("pathname") else {
            call.reject("Pathname was not supplied")
            return
        }

        Self.implementation.page(pathname: pathname)
        call.resolve()
    }

    @objc func reset(_ call: CAPPluginCall) {
        if !Self.initialized {
            call.reject("Segment is not initialized")
            return
        }

        Self.implementation.reset()
        call.resolve()
    }
}
