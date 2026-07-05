import ApplicationServices
import AppKit
import Foundation

public final class AccessibilityAdapter {
    public init() {}

    public func inspectFrontmost() -> JSONValue {
        guard AXIsProcessTrusted() else {
            return .object(["trusted": .bool(false)])
        }

        guard let app = NSWorkspace.shared.frontmostApplication else {
            return .object([
                "trusted": .bool(true),
                "frontmostBundleId": .null,
                "focused": .null
            ])
        }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var focusedValue: CFTypeRef?
        let focusedResult = AXUIElementCopyAttributeValue(
            axApp,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )

        guard focusedResult == .success, let focusedElement = axElement(from: focusedValue) else {
            return .object([
                "trusted": .bool(true),
                "frontmostBundleId": .string(app.bundleIdentifier ?? ""),
                "focused": .null
            ])
        }

        var roleValue: CFTypeRef?
        let roleResult = AXUIElementCopyAttributeValue(
            focusedElement,
            kAXRoleAttribute as CFString,
            &roleValue
        )
        let role = roleResult == .success ? roleValue as? String : nil

        return .object([
            "trusted": .bool(true),
            "frontmostBundleId": .string(app.bundleIdentifier ?? ""),
            "focusedRole": .string(role ?? "")
        ])
    }

    private func axElement(from value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }

        // Swift cannot conditionally cast AX CoreFoundation values; the type ID check above guards this conversion.
        return (value as! AXUIElement)
    }
}
