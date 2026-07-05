import AppKit
import RangentBridge

@main
final class RangentApp: NSObject, NSApplicationDelegate {
    private var server: BridgeServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        server = BridgeServer(socketPath: "/tmp/rangent-bridge.sock")
        try? server?.start()
    }
}
