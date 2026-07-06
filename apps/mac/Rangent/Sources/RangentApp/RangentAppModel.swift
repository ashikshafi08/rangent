import AppKit
import Foundation
import RangentBridge
import SwiftUI

let bridgeSocketPath = "/tmp/rangent-bridge.sock"

@MainActor
final class RangentAppModel: ObservableObject {
    @Published var bridgeState: BridgeState = .starting
    @Published private(set) var permissions = PermissionsAdapter().status()
    @Published private(set) var aiGatewayConfigured = false
    @Published private(set) var lastRefreshed = Date()

    var menuBarSystemImage: String {
        guard bridgeState.isReady else {
            return "bolt.trianglebadge.exclamationmark"
        }

        guard permissions.accessibilityTrusted,
              permissions.screenRecordingGranted,
              aiGatewayConfigured
        else {
            return "bolt.badge.clock"
        }

        return "bolt.circle"
    }

    var overallStatusTitle: String {
        guard bridgeState.isReady else {
            return bridgeState.title
        }

        if !permissions.accessibilityTrusted || !permissions.screenRecordingGranted {
            return "Needs Permissions"
        }

        if !aiGatewayConfigured {
            return "Missing AI Key"
        }

        return "Ready"
    }

    var overallStatusDetail: String {
        switch bridgeState {
        case .starting:
            return "Starting the local Mac bridge."
        case let .ready(socketPath):
            if !permissions.accessibilityTrusted || !permissions.screenRecordingGranted {
                return "Grant Accessibility and Screen Recording to use Mac control."
            }
            if !aiGatewayConfigured {
                return "Set AI_GATEWAY_API_KEY before running agent tasks."
            }
            return "Bridge listening at \(socketPath)."
        case let .failed(message):
            return message
        }
    }

    var evidenceDirectory: URL {
        FileManager.default
            .homeDirectoryForCurrentUser
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("Rangent")
            .appendingPathComponent("evidence")
    }

    func refresh() {
        permissions = PermissionsAdapter().status()
        aiGatewayConfigured = hasLaunchEnvironmentValue("AI_GATEWAY_API_KEY")
        lastRefreshed = Date()
    }

    func openEvidenceDirectory() {
        ensureDirectoryExists(evidenceDirectory)
        NSWorkspace.shared.open(evidenceDirectory)
    }

    func openAccessibilitySettings() {
        openSystemSettingsPane("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    func openScreenRecordingSettings() {
        openSystemSettingsPane("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    private func hasLaunchEnvironmentValue(_ key: String) -> Bool {
        guard let value = ProcessInfo.processInfo.environment[key] else {
            return false
        }

        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func ensureDirectoryExists(_ url: URL) {
        try? FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true
        )
    }

    private func openSystemSettingsPane(_ value: String) {
        guard let url = URL(string: value) else {
            return
        }

        NSWorkspace.shared.open(url)
    }
}

enum BridgeState: Equatable {
    case starting
    case ready(socketPath: String)
    case failed(message: String)

    var isReady: Bool {
        if case .ready = self {
            return true
        }

        return false
    }

    var title: String {
        switch self {
        case .starting:
            return "Starting"
        case .ready:
            return "Bridge Ready"
        case .failed:
            return "Bridge Failed"
        }
    }
}
