import Darwin
import Foundation
import XCTest
@testable import RangentBridge

final class BridgeServerTests: XCTestCase {
    func testSocketFileIsOwnerOnlyAfterStart() throws {
        let socketURL = try makeTemporarySocketURL()
        defer { removeTemporarySocketURL(socketURL) }

        let server = BridgeServer(socketPath: socketURL.path)
        try server.start()

        let permissions = try withExtendedLifetime(server) {
            try socketPermissions(atPath: socketURL.path)
        }
        XCTAssertEqual(permissions, 0o600)
    }

    func testOversizedRequestLineReturnsRequestTooLarge() throws {
        let socketURL = try makeTemporarySocketURL()
        defer { removeTemporarySocketURL(socketURL) }

        let server = BridgeServer(socketPath: socketURL.path)
        try server.start()

        let clientFd = try connectUnixSocket(to: socketURL.path)
        defer { Darwin.close(clientFd) }

        try withExtendedLifetime(server) {
            try sendAll(Data(repeating: UInt8(ascii: "x"), count: 1_048_577) + Data([10]), to: clientFd)
            let responseData = try XCTUnwrap(try readLine(from: clientFd))
            let response = try JSONDecoder().decode(BridgeResponse.self, from: responseData)

            guard case let .failure(id, error) = response else {
                XCTFail("Expected oversized request to fail")
                return
            }

            XCTAssertEqual(id, "unknown")
            XCTAssertEqual(error.code, "request_too_large")
            XCTAssertTrue(error.recoverable)
        }
    }

    func testIncompleteRequestLineTimesOut() throws {
        let socketURL = try makeTemporarySocketURL()
        defer { removeTemporarySocketURL(socketURL) }

        let server = BridgeServer(socketPath: socketURL.path, readTimeout: 0.05)
        try server.start()

        let clientFd = try connectUnixSocket(to: socketURL.path)
        defer { Darwin.close(clientFd) }

        try withExtendedLifetime(server) {
            let responseData = try XCTUnwrap(try readLine(from: clientFd, timeoutMilliseconds: 1_000))
            let response = try JSONDecoder().decode(BridgeResponse.self, from: responseData)

            guard case let .failure(id, error) = response else {
                XCTFail("Expected incomplete request to fail")
                return
            }

            XCTAssertEqual(id, "unknown")
            XCTAssertEqual(error.code, "request_timeout")
            XCTAssertEqual(error.message, "Request timed out before a complete JSON line was received")
            XCTAssertTrue(error.recoverable)
        }
    }

    func testRequestWithoutNewlineFailsInsteadOfDispatchingOnEOF() throws {
        let socketURL = try makeTemporarySocketURL()
        defer { removeTemporarySocketURL(socketURL) }

        let server = BridgeServer(socketPath: socketURL.path)
        try server.start()

        let clientFd = try connectUnixSocket(to: socketURL.path)
        defer { Darwin.close(clientFd) }

        try withExtendedLifetime(server) {
            let request = #"{"id":"req_without_newline","method":"bridge.health","params":{}}"#
            try sendAll(Data(request.utf8), to: clientFd)
            XCTAssertEqual(Darwin.shutdown(clientFd, SHUT_WR), 0)

            let responseData = try XCTUnwrap(try readLine(from: clientFd, timeoutMilliseconds: 1_000))
            let response = try JSONDecoder().decode(BridgeResponse.self, from: responseData)

            guard case let .failure(id, error) = response else {
                XCTFail("Expected EOF before newline to fail")
                return
            }

            XCTAssertEqual(id, "unknown")
            XCTAssertEqual(error.code, "incomplete_request")
            XCTAssertEqual(error.message, "Request stream closed before a newline-delimited JSON frame was received")
            XCTAssertTrue(error.recoverable)
        }
    }

    func testInvalidReadTimeoutFailsClosed() throws {
        let socketURL = try makeTemporarySocketURL()
        defer { removeTemporarySocketURL(socketURL) }

        let server = BridgeServer(socketPath: socketURL.path, readTimeout: .nan)
        try server.start()

        let clientFd = try connectUnixSocket(to: socketURL.path)
        defer { Darwin.close(clientFd) }

        try withExtendedLifetime(server) {
            let responseData = try XCTUnwrap(try readLine(from: clientFd, timeoutMilliseconds: 1_000))
            let response = try JSONDecoder().decode(BridgeResponse.self, from: responseData)

            guard case let .failure(id, error) = response else {
                XCTFail("Expected invalid timeout configuration to fail closed")
                return
            }

            XCTAssertEqual(id, "unknown")
            XCTAssertEqual(error.code, "request_timeout_unavailable")
            XCTAssertEqual(error.message, "Bridge request timeout could not be configured")
            XCTAssertTrue(error.recoverable)
        }
    }
}

private enum BridgeServerTestError: Error {
    case pathTooLong(String)
    case posix(operation: String, errno: Int32)
    case timeout
}

private func makeTemporarySocketURL() throws -> URL {
    let directoryURL = URL(fileURLWithPath: "/tmp", isDirectory: true)
        .appendingPathComponent("rbs-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    return directoryURL.appendingPathComponent("b.sock")
}

private func removeTemporarySocketURL(_ socketURL: URL) {
    try? FileManager.default.removeItem(at: socketURL.deletingLastPathComponent())
}

private func socketPermissions(atPath path: String) throws -> Int {
    var info = stat()
    guard lstat(path, &info) == 0 else {
        throw BridgeServerTestError.posix(operation: "lstat", errno: errno)
    }
    return Int(info.st_mode & 0o777)
}

private func connectUnixSocket(to path: String) throws -> Int32 {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else {
        throw BridgeServerTestError.posix(operation: "socket", errno: errno)
    }

    do {
        var noSigPipe: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout.size(ofValue: noSigPipe)))

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        try copyUnixSocketPath(path, into: &address)

        let connectResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                Darwin.connect(fd, socketAddress, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connectResult == 0 else {
            throw BridgeServerTestError.posix(operation: "connect", errno: errno)
        }

        return fd
    } catch {
        Darwin.close(fd)
        throw error
    }
}

private func copyUnixSocketPath(_ path: String, into address: inout sockaddr_un) throws {
    let pathBytes = Array(path.utf8)
    let pathCapacity = MemoryLayout.size(ofValue: address.sun_path) / MemoryLayout<CChar>.stride
    guard pathBytes.count < pathCapacity else {
        throw BridgeServerTestError.pathTooLong(path)
    }

    withUnsafeMutablePointer(to: &address.sun_path) { pointer in
        pointer.withMemoryRebound(to: CChar.self, capacity: pathCapacity) { buffer in
            for index in 0..<pathBytes.count {
                buffer[index] = CChar(bitPattern: pathBytes[index])
            }
            buffer[pathBytes.count] = 0
        }
    }
}

private func sendAll(_ data: Data, to fd: Int32) throws {
    try data.withUnsafeBytes { buffer in
        guard let baseAddress = buffer.baseAddress else {
            return
        }

        var bytesSent = 0
        while bytesSent < data.count {
            let result = Darwin.send(
                fd,
                baseAddress.advanced(by: bytesSent),
                data.count - bytesSent,
                MSG_NOSIGNAL
            )

            if result > 0 {
                bytesSent += result
            } else if result == -1 && errno == EINTR {
                continue
            } else if result == -1 && (errno == EPIPE || errno == ECONNRESET) {
                return
            } else {
                throw BridgeServerTestError.posix(operation: "send", errno: errno)
            }
        }
    }
}

private func readLine(from fd: Int32, timeoutMilliseconds: Int32 = 3_000) throws -> Data? {
    var data = Data()
    var byte: UInt8 = 0

    while true {
        var pollDescriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let pollResult = poll(&pollDescriptor, 1, timeoutMilliseconds)

        if pollResult == 0 {
            throw BridgeServerTestError.timeout
        }
        guard pollResult > 0 else {
            if errno == EINTR {
                continue
            }
            throw BridgeServerTestError.posix(operation: "poll", errno: errno)
        }

        let readResult = Darwin.read(fd, &byte, 1)
        if readResult == 0 {
            return data.isEmpty ? nil : data
        }
        guard readResult > 0 else {
            if errno == EINTR {
                continue
            }
            throw BridgeServerTestError.posix(operation: "read", errno: errno)
        }
        if byte == 10 {
            return data
        }
        data.append(byte)
    }
}
