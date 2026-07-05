import Foundation
import RangentBridge

let server = BridgeServer(socketPath: "/tmp/rangent-bridge.sock")
try server.start()
RunLoop.main.run()
