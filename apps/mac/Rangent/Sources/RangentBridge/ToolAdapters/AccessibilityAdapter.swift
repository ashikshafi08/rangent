import ApplicationServices
import AppKit
import Foundation

/// Reads the frontmost app's accessibility tree so the agent can perceive real UI:
/// roles, titles, values, and on-screen frames it can use as click targets.
public final class AccessibilityAdapter {
    private let maxDepth: Int
    private let maxChildrenPerElement: Int
    private let maxTotalElements: Int
    private let maxTextLength: Int

    public init(
        maxDepth: Int = 8,
        maxChildrenPerElement: Int = 24,
        maxTotalElements: Int = 250,
        maxTextLength: Int = 400
    ) {
        self.maxDepth = maxDepth
        self.maxChildrenPerElement = maxChildrenPerElement
        self.maxTotalElements = maxTotalElements
        self.maxTextLength = maxTextLength
    }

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
        var result: [String: JSONValue] = [
            "trusted": .bool(true),
            "frontmostBundleId": .string(app.bundleIdentifier ?? "")
        ]

        if let focusedElement = copyElementAttribute(axApp, kAXFocusedUIElementAttribute) {
            result["focusedRole"] = .string(copyStringAttribute(focusedElement, kAXRoleAttribute) ?? "")
            result["focused"] = describeElement(focusedElement, depth: 0, budget: SharedBudget(limit: 1))
        } else {
            result["focusedRole"] = .string("")
            result["focused"] = .null
        }

        if let window = focusedWindow(of: axApp) {
            result["windowTitle"] = .string(copyStringAttribute(window, kAXTitleAttribute) ?? "")
            let budget = SharedBudget(limit: maxTotalElements)
            result["elements"] = describeElement(window, depth: 0, budget: budget)
            result["elementsTruncated"] = .bool(budget.exhausted)
        } else {
            result["windowTitle"] = .null
            result["elements"] = .null
            result["elementsTruncated"] = .bool(false)
        }

        return .object(result)
    }

    // MARK: - Element description

    private final class SharedBudget {
        private(set) var remaining: Int
        private(set) var exhausted = false

        init(limit: Int) {
            remaining = max(1, limit)
        }

        func consume() -> Bool {
            guard remaining > 0 else {
                exhausted = true
                return false
            }
            remaining -= 1
            return true
        }
    }

    private func describeElement(_ element: AXUIElement, depth: Int, budget: SharedBudget) -> JSONValue {
        guard budget.consume() else {
            return .null
        }

        var described: [String: JSONValue] = [:]
        described["role"] = .string(copyStringAttribute(element, kAXRoleAttribute) ?? "")

        if let subrole = copyStringAttribute(element, kAXSubroleAttribute), !subrole.isEmpty {
            described["subrole"] = .string(subrole)
        }
        if let title = copyStringAttribute(element, kAXTitleAttribute), !title.isEmpty {
            described["title"] = .string(truncate(title))
        }
        if let description = copyStringAttribute(element, kAXDescriptionAttribute), !description.isEmpty {
            described["description"] = .string(truncate(description))
        }
        if let value = copyValueDescription(element) {
            described["value"] = .string(truncate(value))
        }
        if let frame = copyFrame(element) {
            described["frame"] = .object([
                "x": .number(frame.origin.x),
                "y": .number(frame.origin.y),
                "width": .number(frame.size.width),
                "height": .number(frame.size.height)
            ])
        }
        if let enabled = copyBoolAttribute(element, kAXEnabledAttribute) {
            described["enabled"] = .bool(enabled)
        }

        if depth < maxDepth {
            let children = describeChildren(element, depth: depth, budget: budget)
            if !children.isEmpty {
                described["children"] = .array(children)
            }
        }

        return .object(described)
    }

    private func describeChildren(_ element: AXUIElement, depth: Int, budget: SharedBudget) -> [JSONValue] {
        guard let children = copyElementArrayAttribute(element, kAXChildrenAttribute) else {
            return []
        }

        var described: [JSONValue] = []
        for child in children.prefix(maxChildrenPerElement) {
            guard budget.remaining > 0 else {
                break
            }
            let value = describeElement(child, depth: depth + 1, budget: budget)
            if case .object = value {
                described.append(value)
            }
        }
        return described
    }

    private func focusedWindow(of axApp: AXUIElement) -> AXUIElement? {
        if let window = copyElementAttribute(axApp, kAXFocusedWindowAttribute) {
            return window
        }
        return copyElementArrayAttribute(axApp, kAXWindowsAttribute)?.first
    }

    // MARK: - AX attribute helpers

    private func copyAttribute(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard result == .success else {
            return nil
        }
        return value
    }

    private func copyStringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
        copyAttribute(element, attribute) as? String
    }

    private func copyBoolAttribute(_ element: AXUIElement, _ attribute: String) -> Bool? {
        copyAttribute(element, attribute) as? Bool
    }

    private func copyValueDescription(_ element: AXUIElement) -> String? {
        guard let value = copyAttribute(element, kAXValueAttribute) else {
            return nil
        }

        if let text = value as? String {
            return text
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        return nil
    }

    private func copyFrame(_ element: AXUIElement) -> CGRect? {
        guard let positionValue = copyAttribute(element, kAXPositionAttribute),
              let sizeValue = copyAttribute(element, kAXSizeAttribute),
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else {
            return nil
        }

        var origin = CGPoint.zero
        var size = CGSize.zero
        // The type ID checks above guard these forced conversions.
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        else {
            return nil
        }

        return CGRect(origin: origin, size: size)
    }

    private func copyElementAttribute(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        axElement(from: copyAttribute(element, attribute))
    }

    private func copyElementArrayAttribute(_ element: AXUIElement, _ attribute: String) -> [AXUIElement]? {
        guard let values = copyAttribute(element, attribute) as? [CFTypeRef] else {
            return nil
        }

        return values.compactMap { axElement(from: $0) }
    }

    private func axElement(from value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }

        // Swift cannot conditionally cast AX CoreFoundation values; the type ID check above guards this conversion.
        return (value as! AXUIElement)
    }

    private func truncate(_ text: String) -> String {
        guard text.count > maxTextLength else {
            return text
        }
        return String(text.prefix(maxTextLength)) + "…"
    }
}
