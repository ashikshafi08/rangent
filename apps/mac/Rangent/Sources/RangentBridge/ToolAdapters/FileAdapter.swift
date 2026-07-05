import Foundation

protocol FileAdapting: AnyObject, Sendable {
    func writeText(path: String, text: String) throws -> Bool
    func readText(path: String) throws -> String
    func exists(path: String) -> Bool
}

public final class FileAdapter: FileAdapting {
    public init() {}

    public func writeText(path: String, text: String) throws -> Bool {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(text.utf8).write(to: url, options: [.atomic])
        return true
    }

    public func readText(path: String) throws -> String {
        try String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8)
    }

    public func exists(path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }
}
