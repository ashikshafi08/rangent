import AppKit
import XCTest
@testable import RangentBridge

final class AppAdapterTests: XCTestCase {
    func testOpenLaunchesWithActivationConfigurationAndWaitsForRunningApplication() {
        let workspace = FakeAppLauncher()
        let url = URL(fileURLWithPath: "/Applications/Example.app")
        let app = FakeRunningApplication(bundleIdentifier: "com.example.App")
        workspace.applicationURLs["com.example.App"] = url
        workspace.runningApplicationResults = [nil, app, app]
        workspace.frontmostBundleIdentifierResults = [nil, "com.example.App"]
        let adapter = AppAdapter(
            appLauncher: workspace,
            runningApplicationPollAttempts: 3,
            pollInterval: 0.25,
            sleep: { workspace.sleepIntervals.append($0) }
        )

        let opened = adapter.open(bundleIdentifier: "com.example.App")

        XCTAssertTrue(opened)
        XCTAssertEqual(workspace.requestedBundleIdentifiers, ["com.example.App"])
        XCTAssertEqual(workspace.openedApplicationURLs, [url])
        XCTAssertEqual(workspace.openConfigurationActivates, [true])
        XCTAssertEqual(workspace.openConfigurationCreatesNewInstances, [false])
        XCTAssertEqual(workspace.sleepIntervals, [0.25, 0.25])
        XCTAssertEqual(app.activationOptions.count, 1)
        XCTAssertTrue(app.activationOptions[0].contains(.activateAllWindows))
    }

    func testActivateWaitsForRunningApplicationBeforeForegrounding() {
        let workspace = FakeAppLauncher()
        let app = FakeRunningApplication(bundleIdentifier: "com.example.App")
        workspace.runningApplicationResults = [nil, app, app]
        workspace.frontmostBundleIdentifierResults = [nil, "com.example.App"]
        let adapter = AppAdapter(
            appLauncher: workspace,
            runningApplicationPollAttempts: 3,
            pollInterval: 0.25,
            sleep: { workspace.sleepIntervals.append($0) }
        )

        let activated = adapter.activate(bundleIdentifier: "com.example.App")

        XCTAssertTrue(activated)
        XCTAssertEqual(workspace.runningApplicationLookups, [
            "com.example.App",
            "com.example.App"
        ])
        XCTAssertEqual(workspace.frontmostBundleIdentifierLookups, 2)
        XCTAssertEqual(workspace.sleepIntervals, [0.25, 0.25])
        XCTAssertEqual(app.activationOptions.count, 1)
        XCTAssertTrue(app.activationOptions[0].contains(.activateAllWindows))
    }

    func testActivateReturnsFalseWhenTargetNeverBecomesFrontmost() {
        let workspace = FakeAppLauncher()
        let app = FakeRunningApplication(bundleIdentifier: "com.example.App")
        workspace.runningApplicationResults = [app]
        workspace.frontmostBundleIdentifierResults = ["com.other.App", "com.other.App"]
        let adapter = AppAdapter(
            appLauncher: workspace,
            runningApplicationPollAttempts: 2,
            pollInterval: 0.25,
            sleep: { workspace.sleepIntervals.append($0) }
        )

        let activated = adapter.activate(bundleIdentifier: "com.example.App")

        XCTAssertFalse(activated)
        XCTAssertEqual(workspace.frontmostBundleIdentifierLookups, 2)
        XCTAssertEqual(workspace.sleepIntervals, [0.25])
        XCTAssertEqual(app.activationOptions.count, 1)
    }
}

private final class FakeAppLauncher: AppLaunching, @unchecked Sendable {
    var applicationURLs: [String: URL] = [:]
    var runningApplicationResults: [(any ApplicationActivating)?] = []
    private(set) var requestedBundleIdentifiers: [String] = []
    private(set) var openedApplicationURLs: [URL] = []
    private(set) var openConfigurationActivates: [Bool] = []
    private(set) var openConfigurationCreatesNewInstances: [Bool] = []
    private(set) var runningApplicationLookups: [String] = []
    private(set) var frontmostBundleIdentifierLookups = 0
    var frontmostBundleIdentifierResults: [String?] = []
    var sleepIntervals: [TimeInterval] = []

    func urlForApplication(withBundleIdentifier bundleIdentifier: String) -> URL? {
        requestedBundleIdentifiers.append(bundleIdentifier)
        return applicationURLs[bundleIdentifier]
    }

    func openApplication(at applicationURL: URL, configuration: NSWorkspace.OpenConfiguration) {
        openedApplicationURLs.append(applicationURL)
        openConfigurationActivates.append(configuration.activates)
        openConfigurationCreatesNewInstances.append(configuration.createsNewApplicationInstance)
    }

    func runningApplication(withBundleIdentifier bundleIdentifier: String) -> (any ApplicationActivating)? {
        runningApplicationLookups.append(bundleIdentifier)
        guard !runningApplicationResults.isEmpty else {
            return nil
        }

        return runningApplicationResults.removeFirst()
    }

    func frontmostBundleIdentifier() -> String? {
        frontmostBundleIdentifierLookups += 1
        guard !frontmostBundleIdentifierResults.isEmpty else {
            return nil
        }

        return frontmostBundleIdentifierResults.removeFirst()
    }
}

private final class FakeRunningApplication: ApplicationActivating, @unchecked Sendable {
    let bundleIdentifier: String?
    var isActive = false
    var activationResult = true
    private(set) var activationOptions: [NSApplication.ActivationOptions] = []

    init(bundleIdentifier: String) {
        self.bundleIdentifier = bundleIdentifier
    }

    func activate(options: NSApplication.ActivationOptions) -> Bool {
        activationOptions.append(options)
        isActive = activationResult
        return activationResult
    }
}
