import Darwin
import Foundation

public enum BridgeServerError: Error, Equatable {
    case socketFailed(Int32)
    case bindFailed(Int32)
    case chmodFailed(Int32)
    case listenFailed(Int32)
    case pathTooLong(String)
}

public final class BridgeServer {
    private static let maxRequestLineBytes = 1_048_576

    private let socketPath: String
    private let dispatcher: BridgeDispatcher
    private let readTimeout: TimeInterval
    private var socketFd: Int32 = -1

    public init(
        socketPath: String,
        dispatcher: BridgeDispatcher = BridgeDispatcher(),
        readTimeout: TimeInterval = 5
    ) {
        self.socketPath = socketPath
        self.dispatcher = dispatcher
        self.readTimeout = readTimeout
    }

    deinit {
        closeServerSocket()
    }

    public func start() throws {
        Self.ignoreSigPipe()
        try? FileManager.default.removeItem(atPath: socketPath)

        socketFd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard socketFd >= 0 else {
            throw BridgeServerError.socketFailed(errno)
        }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)

        let pathBytes = Array(socketPath.utf8)
        let pathCapacity = MemoryLayout.size(ofValue: address.sun_path) / MemoryLayout<CChar>.stride
        guard pathBytes.count < pathCapacity else {
            closeServerSocket()
            throw BridgeServerError.pathTooLong(socketPath)
        }

        withUnsafeMutablePointer(to: &address.sun_path) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: pathCapacity) { buffer in
                for index in 0..<pathBytes.count {
                    buffer[index] = CChar(bitPattern: pathBytes[index])
                }
                buffer[pathBytes.count] = 0
            }
        }

        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                Darwin.bind(socketFd, socketAddress, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }

        guard bindResult == 0 else {
            closeServerSocket()
            throw BridgeServerError.bindFailed(errno)
        }

        guard chmod(socketPath, mode_t(0o600)) == 0 else {
            let chmodErrno = errno
            closeServerSocket()
            throw BridgeServerError.chmodFailed(chmodErrno)
        }

        guard listen(socketFd, 16) == 0 else {
            closeServerSocket()
            throw BridgeServerError.listenFailed(errno)
        }

        let serverFd = socketFd
        let dispatcher = dispatcher
        let readTimeout = readTimeout
        DispatchQueue.global(qos: .userInitiated).async {
            Self.acceptLoop(socketFd: serverFd, dispatcher: dispatcher, readTimeout: readTimeout)
        }
    }

    private func closeServerSocket() {
        if socketFd >= 0 {
            close(socketFd)
            socketFd = -1
        }
    }

    private static func ignoreSigPipe() {
        signal(SIGPIPE, SIG_IGN)
    }

    private static func acceptLoop(socketFd: Int32, dispatcher: BridgeDispatcher, readTimeout: TimeInterval) {
        while true {
            let clientFd = accept(socketFd, nil, nil)
            if clientFd >= 0 {
                DispatchQueue.global(qos: .userInitiated).async {
                    handle(clientFd: clientFd, dispatcher: dispatcher, readTimeout: readTimeout)
                }
            } else {
                break
            }
        }
    }

    private static func handle(clientFd: Int32, dispatcher: BridgeDispatcher, readTimeout: TimeInterval) {
        defer { close(clientFd) }
        disableSigPipe(clientFd: clientFd)
        guard configureReceiveTimeout(clientFd: clientFd, timeout: readTimeout) else {
            writeResponse(.failure(id: "unknown", error: BridgeError(
                code: "request_timeout_unavailable",
                message: "Bridge request timeout could not be configured",
                recoverable: true
            )), clientFd: clientFd)
            return
        }

        let requestData: Data
        switch readLineData(clientFd: clientFd) {
        case let .data(data):
            requestData = data
        case .empty:
            writeResponse(.failure(id: "unknown", error: BridgeError(
                code: "empty_request",
                message: "No JSON request line was received",
                recoverable: true
            )), clientFd: clientFd)
            return
        case .timedOut:
            writeResponse(.failure(id: "unknown", error: BridgeError(
                code: "request_timeout",
                message: "Request timed out before a complete JSON line was received",
                recoverable: true
            )), clientFd: clientFd)
            return
        case .incomplete:
            writeResponse(.failure(id: "unknown", error: BridgeError(
                code: "incomplete_request",
                message: "Request stream closed before a newline-delimited JSON frame was received",
                recoverable: true
            )), clientFd: clientFd)
            return
        case .tooLarge:
            writeResponse(.failure(id: "unknown", error: BridgeError(
                code: "request_too_large",
                message: "Request line exceeded the maximum bridge frame size",
                recoverable: true
            )), clientFd: clientFd)
            return
        }

        do {
            let request = try JSONDecoder().decode(BridgeRequest.self, from: requestData)
            writeResponse(dispatcher.handle(request), clientFd: clientFd)
        } catch {
            writeResponse(.failure(id: "unknown", error: BridgeError(
                code: "invalid_json",
                message: "Request was not valid bridge JSON",
                recoverable: true
            )), clientFd: clientFd)
        }
    }

    private enum RequestLineReadResult {
        case data(Data)
        case empty
        case timedOut
        case incomplete
        case tooLarge
    }

    private static func readLineData(clientFd: Int32) -> RequestLineReadResult {
        var data = Data()
        var byte: UInt8 = 0

        while true {
            let count = Darwin.read(clientFd, &byte, 1)
            if count == 0 {
                return data.isEmpty ? .empty : .incomplete
            }
            if count < 0 {
                if errno == EINTR {
                    continue
                }
                if errno == EAGAIN || errno == EWOULDBLOCK {
                    return .timedOut
                }
                return data.isEmpty ? .empty : .incomplete
            }
            if byte == 10 {
                return data.isEmpty ? .empty : .data(data)
            }
            if data.count == maxRequestLineBytes {
                return .tooLarge
            }
            data.append(byte)
        }
    }

    private static func configureReceiveTimeout(clientFd: Int32, timeout: TimeInterval) -> Bool {
        guard timeout.isFinite, timeout > 0 else {
            return false
        }

        let boundedTimeout = max(timeout, 0.001)
        let seconds = Int(boundedTimeout)
        let microseconds = Int((boundedTimeout - Double(seconds)) * 1_000_000)
        var value = timeval(
            tv_sec: __darwin_time_t(seconds),
            tv_usec: __darwin_suseconds_t(microseconds)
        )

        return setsockopt(
            clientFd,
            SOL_SOCKET,
            SO_RCVTIMEO,
            &value,
            socklen_t(MemoryLayout.size(ofValue: value))
        ) == 0
    }

    private static func disableSigPipe(clientFd: Int32) {
        var value: Int32 = 1
        _ = setsockopt(
            clientFd,
            SOL_SOCKET,
            SO_NOSIGPIPE,
            &value,
            socklen_t(MemoryLayout.size(ofValue: value))
        )
    }

    private static func writeResponse(_ response: BridgeResponse, clientFd: Int32) {
        guard var data = try? JSONEncoder().encode(response) else {
            return
        }

        data.append(10)
        data.withUnsafeBytes { buffer in
            guard let baseAddress = buffer.baseAddress else {
                return
            }

            var bytesWritten = 0
            while bytesWritten < data.count {
                let result = Darwin.send(
                    clientFd,
                    baseAddress.advanced(by: bytesWritten),
                    data.count - bytesWritten,
                    MSG_NOSIGNAL
                )

                if result > 0 {
                    bytesWritten += result
                } else if result == -1 && errno == EINTR {
                    continue
                } else if result == -1 && (errno == EPIPE || errno == ECONNRESET) {
                    return
                } else {
                    return
                }
            }
        }
    }
}
