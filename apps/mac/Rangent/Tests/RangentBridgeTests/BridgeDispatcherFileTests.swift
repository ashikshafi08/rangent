import XCTest
@testable import RangentBridge

final class BridgeDispatcherFileTests: XCTestCase {
    func testFilesWriteWithInvalidPathFailsBeforeLeaseResolutionAndWriting() {
        let fileAdapter = SpyFileAdapter()
        let leaseResolver = SpyFileLeaseResolver()
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_write",
            method: "files.write",
            leaseId: "lease_files",
            params: [
                "path": .string(""),
                "text": .string("hello")
            ]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_write", error: BridgeError(
            code: "invalid_params",
            message: "path is required and must be a non-empty string",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(fileAdapter.writes, [])
    }

    func testFilesWriteWithInvalidTextFailsBeforeLeaseResolutionAndWriting() {
        let fileAdapter = SpyFileAdapter()
        let leaseResolver = SpyFileLeaseResolver()
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_write",
            method: "files.write",
            leaseId: "lease_files",
            params: [
                "path": .string("/tmp/rangent-demo/note.txt"),
                "text": .null
            ]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_write", error: BridgeError(
            code: "invalid_params",
            message: "text is required and must be a string",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(fileAdapter.writes, [])
    }

    func testFilesReadWithInvalidPathFailsBeforeLeaseResolutionAndReading() {
        let fileAdapter = SpyFileAdapter()
        let leaseResolver = SpyFileLeaseResolver()
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_read",
            method: "files.read",
            leaseId: "lease_files",
            params: [:]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_read", error: BridgeError(
            code: "invalid_params",
            message: "path is required and must be a non-empty string",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(fileAdapter.reads, [])
    }

    func testVerifyFileExistsWithInvalidPathFailsBeforeLeaseResolutionAndChecking() {
        let fileAdapter = SpyFileAdapter()
        let leaseResolver = SpyFileLeaseResolver()
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: leaseResolver.resolve
        )
        let request = BridgeRequest(
            id: "req_exists",
            method: "verify.fileExists",
            leaseId: "lease_files",
            params: ["path": .string("")]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_exists", error: BridgeError(
            code: "invalid_params",
            message: "path is required and must be a non-empty string",
            recoverable: true
        )))
        XCTAssertEqual(leaseResolver.requestedIds, [])
        XCTAssertEqual(fileAdapter.existsChecks, [])
    }

    func testFileMethodsWithoutLeaseAreDeniedBeforeAdapterCalls() {
        let fileAdapter = SpyFileAdapter()
        let dispatcher = BridgeDispatcher(fileAdapter: fileAdapter)

        let responses = fileRequests(leaseId: nil).map { dispatcher.handle($0) }

        XCTAssertEqual(responses, [
            BridgeResponse.failure(id: "req_write", error: BridgeError(
                code: "authority_denied",
                message: "mutation requires a lease",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_read", error: BridgeError(
                code: "authority_denied",
                message: "mutation requires a lease",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_exists", error: BridgeError(
                code: "authority_denied",
                message: "mutation requires a lease",
                recoverable: true
            ))
        ])
        XCTAssertTrue(fileAdapter.writes.isEmpty)
        XCTAssertTrue(fileAdapter.reads.isEmpty)
        XCTAssertTrue(fileAdapter.existsChecks.isEmpty)
    }

    func testFileMethodsWithOutOfScopePathAreDeniedBeforeAdapterCalls() {
        let fileAdapter = SpyFileAdapter()
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_files"
                    ? makeFileLease(
                        allowedMethods: ["files.write", "files.read", "verify.fileExists"],
                        allowedPathRoots: ["/tmp/rangent-demo"]
                    )
                    : nil
            }
        )

        let responses = fileRequests(leaseId: "lease_files", path: "/tmp/other-demo/file.txt")
            .map { dispatcher.handle($0) }

        XCTAssertEqual(responses, [
            BridgeResponse.failure(id: "req_write", error: BridgeError(
                code: "authority_denied",
                message: "file target is outside lease scope",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_read", error: BridgeError(
                code: "authority_denied",
                message: "file target is outside lease scope",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_exists", error: BridgeError(
                code: "authority_denied",
                message: "file target is outside lease scope",
                recoverable: true
            ))
        ])
        XCTAssertTrue(fileAdapter.writes.isEmpty)
        XCTAssertTrue(fileAdapter.reads.isEmpty)
        XCTAssertTrue(fileAdapter.existsChecks.isEmpty)
    }

    func testFileMethodsWithEmptyAllowedPathRootsAreDeniedBeforeAdapterCalls() {
        let fileAdapter = SpyFileAdapter()
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_files"
                    ? makeFileLease(
                        allowedMethods: ["files.write", "files.read", "verify.fileExists"],
                        allowedPathRoots: []
                    )
                    : nil
            }
        )

        let responses = fileRequests(leaseId: "lease_files").map { dispatcher.handle($0) }

        XCTAssertEqual(responses, [
            BridgeResponse.failure(id: "req_write", error: BridgeError(
                code: "authority_denied",
                message: "file target is outside lease scope",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_read", error: BridgeError(
                code: "authority_denied",
                message: "file target is outside lease scope",
                recoverable: true
            )),
            BridgeResponse.failure(id: "req_exists", error: BridgeError(
                code: "authority_denied",
                message: "file target is outside lease scope",
                recoverable: true
            ))
        ])
        XCTAssertTrue(fileAdapter.writes.isEmpty)
        XCTAssertTrue(fileAdapter.reads.isEmpty)
        XCTAssertTrue(fileAdapter.existsChecks.isEmpty)
    }

    func testFileMethodsWithInScopePathCallAdapterAndReturnResults() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("rangent-demo", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        let path = allowedRoot.appendingPathComponent("file.txt").path
        let fileAdapter = SpyFileAdapter()
        fileAdapter.writeResult = false
        fileAdapter.readResults[path] = "hello from file"
        fileAdapter.existsResults[path] = true
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_files"
                    ? makeFileLease(
                        allowedMethods: ["files.write", "files.read", "verify.fileExists"],
                        allowedPathRoots: [allowedRoot.path]
                    )
                    : nil
            }
        )

        let responses = fileRequests(leaseId: "lease_files", path: path).map { dispatcher.handle($0) }

        XCTAssertEqual(responses, [
            BridgeResponse.success(id: "req_write", result: .object([
                "written": .bool(false),
                "path": .string(path)
            ])),
            BridgeResponse.success(id: "req_read", result: .object([
                "text": .string("hello from file"),
                "path": .string(path)
            ])),
            BridgeResponse.success(id: "req_exists", result: .object([
                "exists": .bool(true),
                "path": .string(path)
            ]))
        ])
        XCTAssertEqual(fileAdapter.writes, [FileWrite(path: path, text: "hello")])
        XCTAssertEqual(fileAdapter.reads, [path])
        XCTAssertEqual(fileAdapter.existsChecks, [path])
    }

    func testFilesWriteAcceptsContentAlias() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("rangent-demo", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        let path = allowedRoot.appendingPathComponent("file.txt").path
        let fileAdapter = SpyFileAdapter()
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_files"
                    ? makeFileLease(allowedMethods: ["files.write"], allowedPathRoots: [allowedRoot.path])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_write",
            method: "files.write",
            leaseId: "lease_files",
            params: [
                "path": .string(path),
                "content": .string("hello from content")
            ]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.success(id: "req_write", result: .object([
            "written": .bool(true),
            "path": .string(path)
        ])))
        XCTAssertEqual(fileAdapter.writes, [FileWrite(path: path, text: "hello from content")])
    }

    func testFileMethodsExpandTildeBeforeAuthorityAndAdapterCalls() throws {
        let homeRoot = try makeTemporaryHomeDirectory()
        let path = homeRoot.appendingPathComponent("file.txt").path
        let tildeRoot = "~/" + homeRoot.lastPathComponent
        let tildePath = tildeRoot + "/file.txt"
        let fileAdapter = SpyFileAdapter()
        fileAdapter.writeResult = true
        fileAdapter.readResults[path] = "hello from expanded path"
        fileAdapter.existsResults[path] = true
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_files"
                    ? makeFileLease(
                        allowedMethods: ["files.write", "files.read", "verify.fileExists"],
                        allowedPathRoots: [homeRoot.path]
                    )
                    : nil
            }
        )

        let responses = fileRequests(leaseId: "lease_files", path: tildePath).map { dispatcher.handle($0) }

        XCTAssertEqual(responses, [
            BridgeResponse.success(id: "req_write", result: .object([
                "written": .bool(true),
                "path": .string(path)
            ])),
            BridgeResponse.success(id: "req_read", result: .object([
                "text": .string("hello from expanded path"),
                "path": .string(path)
            ])),
            BridgeResponse.success(id: "req_exists", result: .object([
                "exists": .bool(true),
                "path": .string(path)
            ]))
        ])
        XCTAssertEqual(fileAdapter.writes, [FileWrite(path: path, text: "hello")])
        XCTAssertEqual(fileAdapter.reads, [path])
        XCTAssertEqual(fileAdapter.existsChecks, [path])
    }

    func testAdapterThrownErrorReturnsRecoverableRedactedFileError() throws {
        let tempDirectory = try makeTemporaryDirectory()
        let allowedRoot = tempDirectory.appendingPathComponent("rangent-demo", isDirectory: true)
        try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
        let path = allowedRoot.appendingPathComponent("file.txt").path
        let fileAdapter = SpyFileAdapter()
        fileAdapter.readError = NSError(
            domain: "SpyFileAdapter",
            code: 7,
            userInfo: [NSLocalizedDescriptionKey: String(repeating: "secret-file-contents", count: 100)]
        )
        let dispatcher = BridgeDispatcher(
            fileAdapter: fileAdapter,
            leaseResolver: { leaseId in
                leaseId == "lease_files"
                    ? makeFileLease(allowedMethods: ["files.read"], allowedPathRoots: [allowedRoot.path])
                    : nil
            }
        )
        let request = BridgeRequest(
            id: "req_read",
            method: "files.read",
            leaseId: "lease_files",
            params: ["path": .string(path)]
        )

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, BridgeResponse.failure(id: "req_read", error: BridgeError(
            code: "file_error",
            message: "File operation failed",
            recoverable: true
        )))
        if case let .failure(_, error) = response {
            XCTAssertFalse(error.message.contains("secret-file-contents"))
            XCTAssertLessThanOrEqual(error.message.count, 80)
        } else {
            XCTFail("Expected file_error response")
        }
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "RangentBridgeDispatcherFileTests-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }

    private func makeTemporaryHomeDirectory() throws -> URL {
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "RangentBridgeDispatcherFileTests-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }

    private func fileRequests(
        leaseId: String?,
        path: String = "/tmp/rangent-demo/file.txt"
    ) -> [BridgeRequest] {
        [
            BridgeRequest(
                id: "req_write",
                method: "files.write",
                leaseId: leaseId,
                params: [
                    "path": .string(path),
                    "text": .string("hello")
                ]
            ),
            BridgeRequest(
                id: "req_read",
                method: "files.read",
                leaseId: leaseId,
                params: ["path": .string(path)]
            ),
            BridgeRequest(
                id: "req_exists",
                method: "verify.fileExists",
                leaseId: leaseId,
                params: ["path": .string(path)]
            )
        ]
    }
}

private struct FileWrite: Equatable {
    let path: String
    let text: String
}

private final class SpyFileAdapter: FileAdapting, @unchecked Sendable {
    var writeResult = true
    var readResults: [String: String] = [:]
    var existsResults: [String: Bool] = [:]
    var writeError: Error?
    var readError: Error?
    private(set) var writes: [FileWrite] = []
    private(set) var reads: [String] = []
    private(set) var existsChecks: [String] = []

    func writeText(path: String, text: String) throws -> Bool {
        writes.append(FileWrite(path: path, text: text))
        if let writeError {
            throw writeError
        }
        return writeResult
    }

    func readText(path: String) throws -> String {
        reads.append(path)
        if let readError {
            throw readError
        }
        return readResults[path] ?? ""
    }

    func exists(path: String) -> Bool {
        existsChecks.append(path)
        return existsResults[path] ?? false
    }
}

private final class SpyFileLeaseResolver: @unchecked Sendable {
    private(set) var requestedIds: [String] = []

    func resolve(_ id: String) -> Lease? {
        requestedIds.append(id)
        return makeFileLease(
            allowedMethods: ["files.write", "files.read", "verify.fileExists"],
            allowedPathRoots: ["/tmp/rangent-demo"]
        )
    }
}

private func makeFileLease(
    allowedMethods: Set<String>,
    allowedPathRoots: Set<String>
) -> Lease {
    Lease(
        id: "lease_files",
        mode: .normal,
        subject: "File dispatch test",
        intent: "exercise selected-folder file dispatcher behavior",
        allowedMethods: allowedMethods,
        allowedApps: [],
        allowedPathRoots: allowedPathRoots,
        createdFromTranscript: "Test requested file dispatcher behavior.",
        expiresAt: Date(timeIntervalSince1970: 4_102_444_800),
        revoked: false
    )
}
