import XCTest
@testable import RangentBridge

final class FileAdapterTests: XCTestCase {
    func testListSortsByModifiedDateAndHonorsLimit() throws {
        let root = try makeTemporaryDirectory()
        let older = root.appendingPathComponent("older.txt")
        let newer = root.appendingPathComponent("newer.txt")
        try "old".write(to: older, atomically: true, encoding: .utf8)
        try "new".write(to: newer, atomically: true, encoding: .utf8)
        try setModifiedDate(Date(timeIntervalSince1970: 100), for: older)
        try setModifiedDate(Date(timeIntervalSince1970: 200), for: newer)

        let items = try FileAdapter().list(
            path: root.path,
            options: FileListOptions(limit: 1, sortBy: .modifiedAt)
        )

        XCTAssertEqual(items.map(\.name), ["newer.txt"])
    }

    func testSearchFiltersByNameExtensionAndDepth() throws {
        let root = try makeTemporaryDirectory()
        let latestScreenshot = root.appendingPathComponent("Screenshot 2026-07-06.png")
        let olderScreenshot = root.appendingPathComponent("Screenshot 2026-07-05.png")
        let ignoredJPEG = root.appendingPathComponent("notes.jpeg")
        let nested = root.appendingPathComponent("nested", isDirectory: true)
        let tooDeep = nested.appendingPathComponent("Screenshot too deep.png")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data([1]).write(to: latestScreenshot)
        try Data([2]).write(to: olderScreenshot)
        try Data([3]).write(to: ignoredJPEG)
        try Data([4]).write(to: tooDeep)
        try setModifiedDate(Date(timeIntervalSince1970: 300), for: latestScreenshot)
        try setModifiedDate(Date(timeIntervalSince1970: 200), for: olderScreenshot)
        try setModifiedDate(Date(timeIntervalSince1970: 400), for: tooDeep)

        let items = try FileAdapter().search(options: FileSearchOptions(
            roots: [root.path],
            nameContains: "screenshot",
            extensions: ["png"],
            limit: 2,
            sortBy: .modifiedAt,
            maxDepth: 0,
            includeHidden: false
        ))

        XCTAssertEqual(items.map(\.name), [
            "Screenshot 2026-07-06.png",
            "Screenshot 2026-07-05.png"
        ])
    }

    func testHiddenFilesAreSkippedByDefault() throws {
        let root = try makeTemporaryDirectory()
        let hidden = root.appendingPathComponent(".secret.txt")
        let visible = root.appendingPathComponent("visible.txt")
        try "secret".write(to: hidden, atomically: true, encoding: .utf8)
        try "visible".write(to: visible, atomically: true, encoding: .utf8)

        let items = try FileAdapter().list(path: root.path, options: .default)

        XCTAssertEqual(items.map(\.name), ["visible.txt"])
    }

    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "RangentFileAdapterTests-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }

    private func setModifiedDate(_ date: Date, for url: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
    }
}
