import CoreGraphics
import Foundation

protocol InputAdapting: AnyObject, Sendable {
    func click(x: Double, y: Double) -> Bool
    func type(text: String) -> Bool
    func hotkey(keys: [String]) -> Bool
}

enum KeyboardStroke: Equatable {
    case unicode(String)
    case keyCode(CGKeyCode)
}

public final class InputAdapter: InputAdapting {
    public init() {}

    public func click(x: Double, y: Double) -> Bool {
        let point = CGPoint(x: x, y: y)
        guard
            let down = CGEvent(
                mouseEventSource: nil,
                mouseType: .leftMouseDown,
                mouseCursorPosition: point,
                mouseButton: .left
            ),
            let up = CGEvent(
                mouseEventSource: nil,
                mouseType: .leftMouseUp,
                mouseCursorPosition: point,
                mouseButton: .left
            )
        else {
            return false
        }

        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    public func type(text: String) -> Bool {
        guard !text.isEmpty else {
            return false
        }

        for stroke in Self.keyboardPlan(for: text) {
            guard post(stroke) else {
                return false
            }
            usleep(500)
        }
        return true
    }

    public func hotkey(keys: [String]) -> Bool {
        guard let hotkey = Self.parseHotkey(keys) else {
            return false
        }
        guard
            let down = CGEvent(keyboardEventSource: nil, virtualKey: hotkey.keyCode, keyDown: true),
            let up = CGEvent(keyboardEventSource: nil, virtualKey: hotkey.keyCode, keyDown: false)
        else {
            return false
        }

        down.flags = hotkey.flags
        up.flags = hotkey.flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    private static func parseHotkey(_ keys: [String]) -> Hotkey? {
        guard (1...5).contains(keys.count) else {
            return nil
        }

        var flags: CGEventFlags = []
        var primaryKeyCode: CGKeyCode?

        for key in keys.map(normalizedKey) {
            if let modifier = modifierFlags[key] {
                flags.formUnion(modifier)
                continue
            }

            guard primaryKeyCode == nil, let keyCode = keyCodes[key] else {
                return nil
            }
            primaryKeyCode = keyCode
        }

        guard let primaryKeyCode else {
            return nil
        }

        return Hotkey(keyCode: primaryKeyCode, flags: flags)
    }

    private static func normalizedKey(_ key: String) -> String {
        key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func keyboardPlan(for text: String) -> [KeyboardStroke] {
        text.map { character in
            switch character {
            case "\n", "\r":
                return .keyCode(36)
            case "\t":
                return .keyCode(48)
            default:
                return .unicode(String(character))
            }
        }
    }

    private func post(_ stroke: KeyboardStroke) -> Bool {
        switch stroke {
        case let .keyCode(keyCode):
            return postKeyCode(keyCode)
        case let .unicode(text):
            return postUnicode(text)
        }
    }

    private func postKeyCode(_ keyCode: CGKeyCode) -> Bool {
        guard
            let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
            let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false)
        else {
            return false
        }

        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    private func postUnicode(_ text: String) -> Bool {
        let utf16 = Array(text.utf16)
        guard
            let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
            let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
        else {
            return false
        }

        utf16.withUnsafeBufferPointer { buffer in
            down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: buffer.baseAddress)
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    private static let modifierFlags: [String: CGEventFlags] = [
        "command": .maskCommand,
        "cmd": .maskCommand,
        "shift": .maskShift,
        "option": .maskAlternate,
        "alt": .maskAlternate,
        "control": .maskControl,
        "ctrl": .maskControl
    ]

    private static let keyCodes: [String: CGKeyCode] = [
        "a": 0,
        "s": 1,
        "d": 2,
        "f": 3,
        "h": 4,
        "g": 5,
        "z": 6,
        "x": 7,
        "c": 8,
        "v": 9,
        "b": 11,
        "q": 12,
        "w": 13,
        "e": 14,
        "r": 15,
        "y": 16,
        "t": 17,
        "1": 18,
        "2": 19,
        "3": 20,
        "4": 21,
        "6": 22,
        "5": 23,
        "equal": 24,
        "9": 25,
        "7": 26,
        "minus": 27,
        "8": 28,
        "0": 29,
        "o": 31,
        "u": 32,
        "i": 34,
        "p": 35,
        "return": 36,
        "enter": 36,
        "l": 37,
        "j": 38,
        "k": 40,
        "n": 45,
        "m": 46,
        "tab": 48,
        "space": 49,
        "delete": 51,
        "backspace": 51,
        "escape": 53,
        "esc": 53,
        "left": 123,
        "leftarrow": 123,
        "right": 124,
        "rightarrow": 124,
        "down": 125,
        "downarrow": 125,
        "up": 126,
        "uparrow": 126
    ]
}

private struct Hotkey {
    let keyCode: CGKeyCode
    let flags: CGEventFlags
}
