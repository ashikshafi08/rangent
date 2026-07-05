import AppKit
import Foundation
import RangentBridge

@main
struct RangentAppMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = RangentAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

final class RangentAppDelegate: NSObject, NSApplicationDelegate {
    private var server: BridgeServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let server = BridgeServer(socketPath: "/tmp/rangent-bridge.sock")
            try server.start()
            self.server = server
            fputs("Rangent bridge listening on /tmp/rangent-bridge.sock\n", stderr)
        } catch {
            fputs("Rangent bridge failed to start: \(error)\n", stderr)
            NSApp.terminate(nil)
        }
    }
}
