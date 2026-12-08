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

    private var initialized = false
    private let implementation = SegmentClient()

    @objc func initialize(_ call: CAPPluginCall) {
        if initialized {
            call.resolve()
            return
        }
        guard let key = call.getString("key") else {
            call.reject("Write key is required to initialize plugin")
            return
        }
        let trackLifecycle = call.getBool("trackLifecycle", false)
        implementation.initialize(key: key, trackLifecycle: trackLifecycle)
        initialized = true
        call.resolve()
    }

    @objc func identify(_ call: CAPPluginCall) {
        if !initialized {
            call.reject("Segment is not initialized")
            return
        }
        guard let userId = call.getString("userId") else {
            call.reject("User ID is required for 'identify' but not supplied")
            return
        }

        let traits: [String: Any] = call.getObject("traits") ?? [:]
        implementation.identify(userId: userId, traits: traits)
        call.resolve()
    }

    @objc func track(_ call: CAPPluginCall) {
        if !initialized {
            call.reject("Segment is not initialized")
            return
        }
        guard let eventName = call.getString("eventName") else {
            call.reject("Event name is not supplied")
            return
        }

        let properties: [String: Any] = call.getObject("properties") ?? [:]
        implementation.track(eventName: eventName, properties: properties)
        call.resolve()
    }

    @objc func page(_ call: CAPPluginCall) {
        if !initialized {
            call.reject("Segment is not initialized")
            return
        }
        guard let pathname = call.getString("pathname") else {
            call.reject("Pathname was not supplied")
            return
        }

        implementation.page(pathname: pathname)
        call.resolve()
    }

    @objc func reset(_ call: CAPPluginCall) {
        if !initialized {
            call.reject("Segment is not initialized")
            return
        }

        implementation.reset()
        call.resolve()
    }
}
