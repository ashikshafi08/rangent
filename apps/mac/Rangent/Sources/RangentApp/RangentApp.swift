import AppKit
import Foundation
import RangentBridge
import SwiftUI

@main
struct RangentAppMain: App {
    @NSApplicationDelegateAdaptor(RangentAppDelegate.self)
    private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            RangentMenuView(model: appDelegate.model)
        } label: {
            Label("Rangent", systemImage: appDelegate.model.menuBarSystemImage)
        }
        .menuBarExtraStyle(.window)

        Settings {
            RangentSettingsView(model: appDelegate.model)
        }
    }
}

@MainActor
final class RangentAppDelegate: NSObject, NSApplicationDelegate {
    let model = RangentAppModel()

    private var server: BridgeServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        startBridge()
        model.refresh()
    }

    private func startBridge() {
        do {
            let server = BridgeServer(socketPath: bridgeSocketPath)
            try server.start()
            self.server = server
            model.bridgeState = .ready(socketPath: bridgeSocketPath)
            fputs("Rangent bridge listening on \(bridgeSocketPath)\n", stderr)
        } catch {
            model.bridgeState = .failed(message: String(describing: error))
            fputs("Rangent bridge failed to start: \(error)\n", stderr)
        }
    }
}
