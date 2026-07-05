import CoreGraphics
import Foundation

/// Lists on-screen windows so the agent can see what is actually visible
/// and pick real targets instead of guessing.
public final class WindowAdapter {
    public init() {}

    public func listWindows() -> JSONValue {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windowInfo = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return .array([])
        }

        let windows = windowInfo.compactMap { info -> JSONValue? in
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else {
                return nil
            }

            var described: [String: JSONValue] = [:]
            if let windowNumber = info[kCGWindowNumber as String] as? Int {
                described["windowNumber"] = .number(Double(windowNumber))
            }
            if let ownerName = info[kCGWindowOwnerName as String] as? String {
                described["ownerName"] = .string(ownerName)
            }
            if let ownerPID = info[kCGWindowOwnerPID as String] as? Int {
                described["ownerPid"] = .number(Double(ownerPID))
            }
            // kCGWindowName is only populated when Screen Recording permission is granted.
            if let title = info[kCGWindowName as String] as? String {
                described["title"] = .string(title)
            }
            if let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
               let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) {
                described["bounds"] = .object([
                    "x": .number(bounds.origin.x),
                    "y": .number(bounds.origin.y),
                    "width": .number(bounds.size.width),
                    "height": .number(bounds.size.height)
                ])
            }
            if let isOnScreen = info[kCGWindowIsOnscreen as String] as? Bool {
                described["isOnScreen"] = .bool(isOnScreen)
            }

            return .object(described)
        }

        return .array(windows)
    }
}
