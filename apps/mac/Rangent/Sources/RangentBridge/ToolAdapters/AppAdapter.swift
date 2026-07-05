import AppKit
import Foundation

public final class AppAdapter: AppAdapting {
    public init() {}

    public func frontmost() -> [String: JSONValue] {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return ["name": .null, "bundleId": .null, "pid": .null]
        }

        return [
            "name": .string(app.localizedName ?? ""),
            "bundleId": .string(app.bundleIdentifier ?? ""),
            "pid": .number(Double(app.processIdentifier))
        ]
    }

    public func listRunning() -> JSONValue {
        .array(NSWorkspace.shared.runningApplications.map { app in
            .object([
                "name": .string(app.localizedName ?? ""),
                "bundleId": .string(app.bundleIdentifier ?? ""),
                "pid": .number(Double(app.processIdentifier)),
                "isActive": .bool(app.isActive)
            ])
        })
    }

    public func open(bundleIdentifier: String) -> Bool {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return false
        }

        return NSWorkspace.shared.open(url)
    }

    public func activate(bundleIdentifier: String) -> Bool {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            return false
        }

        return app.activate(options: [.activateAllWindows])
    }
}
