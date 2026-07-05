import Foundation

public final class BridgeServer {
    private let socketPath: String

    public init(socketPath: String) {
        self.socketPath = socketPath
    }

    public func start() throws {
        print("Rangent bridge configured at \(socketPath)")
    }
}
