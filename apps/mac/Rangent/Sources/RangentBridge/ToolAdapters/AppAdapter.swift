import AppKit
import Foundation

protocol ApplicationActivating: AnyObject, Sendable {
    var bundleIdentifier: String? { get }
    var isActive: Bool { get }

    func activate(options: NSApplication.ActivationOptions) -> Bool
}

extension NSRunningApplication: ApplicationActivating {}

protocol AppLaunching: AnyObject, Sendable {
    func urlForApplication(withBundleIdentifier bundleIdentifier: String) -> URL?
    func openApplication(at applicationURL: URL, configuration: NSWorkspace.OpenConfiguration)
    func runningApplication(withBundleIdentifier bundleIdentifier: String) -> (any ApplicationActivating)?
    func frontmostBundleIdentifier() -> String?
}

private final class NSWorkspaceAppLauncher: AppLaunching, @unchecked Sendable {
    func urlForApplication(withBundleIdentifier bundleIdentifier: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
    }

    func openApplication(at applicationURL: URL, configuration: NSWorkspace.OpenConfiguration) {
        NSWorkspace.shared.openApplication(at: applicationURL, configuration: configuration) { _, _ in }
    }

    func runningApplication(withBundleIdentifier bundleIdentifier: String) -> (any ApplicationActivating)? {
        NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleIdentifier }
    }

    func frontmostBundleIdentifier() -> String? {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }
}

public final class AppAdapter: AppAdapting {
    private let appLauncher: any AppLaunching
    private let runningApplicationPollAttempts: Int
    private let pollInterval: TimeInterval
    private let sleep: @Sendable (TimeInterval) -> Void

    public convenience init() {
        self.init(appLauncher: NSWorkspaceAppLauncher())
    }

    init(
        appLauncher: any AppLaunching,
        runningApplicationPollAttempts: Int = 40,
        pollInterval: TimeInterval = 0.05,
        sleep: @escaping @Sendable (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }
    ) {
        self.appLauncher = appLauncher
        self.runningApplicationPollAttempts = max(1, runningApplicationPollAttempts)
        self.pollInterval = pollInterval
        self.sleep = sleep
    }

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
        guard let url = appLauncher.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return false
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        appLauncher.openApplication(at: url, configuration: configuration)

        guard let app = waitForRunningApplication(bundleIdentifier: bundleIdentifier) else {
            return false
        }

        activate(app)
        _ = waitForFrontmostApplication(bundleIdentifier: bundleIdentifier)
        return true
    }

    public func activate(bundleIdentifier: String) -> Bool {
        guard let app = waitForRunningApplication(bundleIdentifier: bundleIdentifier) else {
            return false
        }

        if !app.isActive {
            activate(app)
        }

        return waitForFrontmostApplication(bundleIdentifier: bundleIdentifier)
    }

    private func activate(_ app: any ApplicationActivating) {
        _ = app.activate(options: foregroundActivationOptions)
    }

    private var foregroundActivationOptions: NSApplication.ActivationOptions {
        var options: NSApplication.ActivationOptions = [.activateAllWindows]
        if #unavailable(macOS 14) {
            options.insert(.activateIgnoringOtherApps)
        }
        return options
    }

    private func waitForRunningApplication(bundleIdentifier: String) -> (any ApplicationActivating)? {
        for attempt in 0..<runningApplicationPollAttempts {
            if let app = appLauncher.runningApplication(withBundleIdentifier: bundleIdentifier) {
                return app
            }

            sleepBeforeNextPollIfNeeded(attempt: attempt)
        }

        return nil
    }

    private func waitForFrontmostApplication(bundleIdentifier: String) -> Bool {
        for attempt in 0..<runningApplicationPollAttempts {
            if appLauncher.frontmostBundleIdentifier() == bundleIdentifier {
                return true
            }

            sleepBeforeNextPollIfNeeded(attempt: attempt)
        }

        return false
    }

    private func sleepBeforeNextPollIfNeeded(attempt: Int) {
        guard attempt < runningApplicationPollAttempts - 1 else {
            return
        }

        sleep(pollInterval)
    }
}
