import Foundation

enum FileSortKey: String, Equatable {
    case name
    case modifiedAt
    case size
}

struct FileListOptions: Equatable {
    static let `default` = FileListOptions()

    var limit = 100
    var sortBy = FileSortKey.name
    var includeHidden = false
}

struct FileSearchOptions: Equatable {
    let roots: [String]
    var nameContains: String?
    var extensions: [String] = []
    var limit = 50
    var sortBy = FileSortKey.modifiedAt
    var maxDepth = 0
    var includeHidden = false
}

struct FileMetadata: Equatable {
    let path: String
    let name: String
    let isDirectory: Bool
    var sizeBytes: Int?
    var modifiedAt: String?
}

protocol FileAdapting: AnyObject, Sendable {
    func writeText(path: String, text: String) throws -> Bool
    func readText(path: String) throws -> String
    func exists(path: String) -> Bool
    func list(path: String, options: FileListOptions) throws -> [FileMetadata]
    func search(options: FileSearchOptions) throws -> [FileMetadata]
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

    func list(path: String, options: FileListOptions = .default) throws -> [FileMetadata] {
        let url = URL(fileURLWithPath: path)
        let directoryOptions: FileManager.DirectoryEnumerationOptions = options.includeHidden
            ? []
            : [.skipsHiddenFiles]
        let urls = try FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [],
            options: directoryOptions
        )

        return limit(sort(urls.map(metadata), by: options.sortBy), to: options.limit)
    }

    func search(options: FileSearchOptions) throws -> [FileMetadata] {
        var matches: [FileMetadata] = []

        for root in options.roots {
            try appendSearchMatches(fromRoot: root, options: options, into: &matches)
        }

        return limit(sort(matches, by: options.sortBy), to: options.limit)
    }

    private func appendSearchMatches(
        fromRoot root: String,
        options: FileSearchOptions,
        into matches: inout [FileMetadata]
    ) throws {
        let rootURL = URL(fileURLWithPath: root)
        let directoryOptions: FileManager.DirectoryEnumerationOptions = options.includeHidden
            ? []
            : [.skipsHiddenFiles]

        var directories = [(url: rootURL, depth: 0)]
        while let directory = directories.popLast() {
            let urls: [URL]
            do {
                urls = try FileManager.default.contentsOfDirectory(
                    at: directory.url,
                    includingPropertiesForKeys: [],
                    options: directoryOptions
                )
            } catch {
                if directory.depth == 0 {
                    throw error
                }
                continue
            }

            for url in urls {
                var item: FileMetadata?
                if fileNameMatches(fileName(for: url), options: options) {
                    item = metadata(url)
                    if let item {
                        matches.append(item)
                    }
                }

                if directory.depth < options.maxDepth {
                    let item = item ?? metadata(url)
                    if item.isDirectory {
                        directories.append((url: url, depth: directory.depth + 1))
                    }
                }
            }
        }
    }

    private func fileNameMatches(_ name: String, options: FileSearchOptions) -> Bool {
        if let nameContains = options.nameContains,
           !name.localizedCaseInsensitiveContains(nameContains) {
            return false
        }

        guard !options.extensions.isEmpty else {
            return true
        }

        let ext = (name as NSString).pathExtension.lowercased()
        return options.extensions.contains(ext)
    }

    private func metadata(_ url: URL) -> FileMetadata {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let fileType = attributes?[.type] as? FileAttributeType
        let modifiedAt = attributes?[.modificationDate] as? Date
        let size = attributes?[.size] as? NSNumber
        return FileMetadata(
            path: url.path,
            name: fileName(for: url),
            isDirectory: fileType == .typeDirectory,
            sizeBytes: size.map { $0.intValue },
            modifiedAt: modifiedAt.map(formatDate)
        )
    }

    private func sort(_ items: [FileMetadata], by sortKey: FileSortKey) -> [FileMetadata] {
        switch sortKey {
        case .name:
            return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .modifiedAt:
            return items.sorted { ($0.modifiedAt ?? "") > ($1.modifiedAt ?? "") }
        case .size:
            return items.sorted { ($0.sizeBytes ?? -1) > ($1.sizeBytes ?? -1) }
        }
    }

    private func limit(_ items: [FileMetadata], to limit: Int) -> [FileMetadata] {
        Array(items.prefix(max(0, limit)))
    }

    private func fileName(for url: URL) -> String {
        let name = url.lastPathComponent
        return name.isEmpty ? url.path : name
    }
}

private func formatDate(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    return formatter.string(from: date)
}
