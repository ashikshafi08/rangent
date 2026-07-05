import Foundation
import RangentBridge

let socketPath = ProcessInfo.processInfo.environment["RANGENT_BRIDGE_SOCKET"]
    ?? "/tmp/rangent-bridge.sock"
let server = BridgeServer(socketPath: socketPath)
try server.start()
FileHandle.standardError.write(Data("rangent bridge listening on \(socketPath)\n".utf8))
RunLoop.main.run()
