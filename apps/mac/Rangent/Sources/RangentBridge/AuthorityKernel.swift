import Foundation

public enum LeaseMode: String, Codable, Equatable {
    case normal
    case sudo
}

public struct Lease: Codable, Equatable {
    public let id: String
    public let mode: LeaseMode
    public let subject: String
    public let intent: String
    public let allowedMethods: Set<String>
    public let allowedApps: Set<String>
    public let allowedPathRoots: Set<String>
    public let createdFromTranscript: String
    public let expiresAt: Date
    public let revoked: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case mode
        case subject
        case intent
        case allowedMethods
        case allowedApps
        case allowedPathRoots
        case createdFromTranscript
        case expiresAt
        case revoked
    }

    public init(
        id: String,
        mode: LeaseMode,
        subject: String,
        intent: String,
        allowedMethods: Set<String>,
        allowedApps: Set<String>,
        allowedPathRoots: Set<String>,
        createdFromTranscript: String,
        expiresAt: Date,
        revoked: Bool
    ) {
        self.id = id
        self.mode = mode
        self.subject = subject
        self.intent = intent
        self.allowedMethods = allowedMethods
        self.allowedApps = allowedApps
        self.allowedPathRoots = allowedPathRoots
        self.createdFromTranscript = createdFromTranscript
        self.expiresAt = expiresAt
        self.revoked = revoked
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let expiresAtString = try container.decode(String.self, forKey: .expiresAt)

        guard let expiresAt = Self.decodeExpiresAt(expiresAtString) else {
            throw DecodingError.dataCorruptedError(
                forKey: .expiresAt,
                in: container,
                debugDescription: "expiresAt must be an ISO-8601 datetime string"
            )
        }

        self.id = try container.decode(String.self, forKey: .id)
        self.mode = try container.decode(LeaseMode.self, forKey: .mode)
        self.subject = try container.decode(String.self, forKey: .subject)
        self.intent = try container.decode(String.self, forKey: .intent)
        self.allowedMethods = try container.decode(Set<String>.self, forKey: .allowedMethods)
        self.allowedApps = try container.decodeIfPresent(Set<String>.self, forKey: .allowedApps) ?? []
        self.allowedPathRoots = try container.decodeIfPresent(Set<String>.self, forKey: .allowedPathRoots) ?? []
        self.createdFromTranscript = try container.decode(String.self, forKey: .createdFromTranscript)
        self.expiresAt = expiresAt
        self.revoked = try container.decodeIfPresent(Bool.self, forKey: .revoked) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(mode, forKey: .mode)
        try container.encode(subject, forKey: .subject)
        try container.encode(intent, forKey: .intent)
        try container.encode(allowedMethods, forKey: .allowedMethods)
        try container.encode(allowedApps, forKey: .allowedApps)
        try container.encode(allowedPathRoots, forKey: .allowedPathRoots)
        try container.encode(createdFromTranscript, forKey: .createdFromTranscript)
        try container.encode(Self.encodeExpiresAt(expiresAt), forKey: .expiresAt)
        try container.encode(revoked, forKey: .revoked)
    }

    private static func decodeExpiresAt(_ value: String) -> Date? {
        iso8601Formatter(includeFractionalSeconds: true).date(from: value)
            ?? iso8601Formatter(includeFractionalSeconds: false).date(from: value)
    }

    private static func encodeExpiresAt(_ value: Date) -> String {
        iso8601Formatter(includeFractionalSeconds: true).string(from: value)
    }

    private static func iso8601Formatter(includeFractionalSeconds: Bool) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = includeFractionalSeconds
            ? [.withInternetDateTime, .withFractionalSeconds]
            : [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }
}

public struct AuthorityDecision: Equatable {
    public let allowed: Bool
    public let reason: String
}

public final class AuthorityKernel {
    public init() {}

    public func decide(
        method: String,
        lease: Lease?,
        targetBundleIdentifier: String? = nil,
        targetPath: String? = nil,
        now: Date = Date()
    ) -> AuthorityDecision {
        if isObservation(method) {
            return AuthorityDecision(allowed: true, reason: "observation methods are allowed")
        }

        guard let lease else {
            return AuthorityDecision(allowed: false, reason: "mutation requires a lease")
        }

        if lease.revoked {
            return AuthorityDecision(allowed: false, reason: "lease is revoked")
        }

        if lease.expiresAt <= now {
            return AuthorityDecision(allowed: false, reason: "lease is expired")
        }

        if !lease.allowedMethods.contains(method) {
            return AuthorityDecision(allowed: false, reason: "method is outside lease scope")
        }

        if isAppMutation(method) {
            guard let targetBundleIdentifier, !targetBundleIdentifier.isEmpty else {
                return AuthorityDecision(allowed: false, reason: "app target is required")
            }

            if !allowsAppTarget(targetBundleIdentifier, in: lease.allowedApps) {
                return AuthorityDecision(allowed: false, reason: "app target is outside lease scope")
            }
        }

        if isFileMethod(method) {
            guard let targetPath, !targetPath.isEmpty else {
                return AuthorityDecision(allowed: false, reason: "file target is required")
            }

            if !isPath(targetPath, inside: lease.allowedPathRoots) {
                return AuthorityDecision(allowed: false, reason: "file target is outside lease scope")
            }
        }

        if requiresSudo(method) && lease.mode != .sudo {
            return AuthorityDecision(allowed: false, reason: "method requires sudo lease")
        }

        return AuthorityDecision(allowed: true, reason: "method is inside lease scope")
    }

    private func isObservation(_ method: String) -> Bool {
        Set([
            "bridge.health",
            "permissions.status",
            "apps.frontmost",
            "apps.listRunning",
            "windows.list",
            "screen.capture",
            "ax.inspect",
            "mac.wait",
            "mac.observe"
        ]).contains(method)
    }

    private func isAppMutation(_ method: String) -> Bool {
        Set([
            "apps.open",
            "apps.activate",
            "input.click",
            "input.type",
            "input.hotkey"
        ]).contains(method)
    }

    private func allowsAppTarget(_ targetBundleIdentifier: String, in allowedApps: Set<String>) -> Bool {
        allowedApps.contains("*") || allowedApps.contains(targetBundleIdentifier)
    }

    private func isFileMethod(_ method: String) -> Bool {
        Set([
            "files.read",
            "files.write",
            "files.list",
            "files.search",
            "verify.fileExists"
        ]).contains(method)
    }

    private func isPath(_ targetPath: String, inside allowedPathRoots: Set<String>) -> Bool {
        guard let canonicalTarget = canonicalTargetFilePath(targetPath) else {
            return false
        }

        return allowedPathRoots.contains { root in
            guard let canonicalRoot = canonicalExistingFilePath(root) else {
                return false
            }

            if canonicalTarget == canonicalRoot {
                return true
            }

            let rootPrefix = canonicalRoot.hasSuffix("/") ? canonicalRoot : "\(canonicalRoot)/"
            return canonicalTarget.hasPrefix(rootPrefix)
        }
    }

    private func canonicalExistingFilePath(_ path: String) -> String? {
        guard let fileURL = absoluteFileURL(path),
              FileManager.default.fileExists(atPath: fileURL.path)
        else {
            return nil
        }

        return fileURL.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private func canonicalTargetFilePath(_ path: String) -> String? {
        guard let fileURL = absoluteFileURL(path) else {
            return nil
        }

        var ancestorPath = fileURL.path
        var missingComponents: [String] = []
        let fileManager = FileManager.default

        while true {
            if fileManager.fileExists(atPath: ancestorPath) {
                let ancestorURL = URL(fileURLWithPath: ancestorPath)
                let resolvedAncestorURL = ancestorURL.resolvingSymlinksInPath().standardizedFileURL
                return appendPathComponents(missingComponents, to: resolvedAncestorURL)
                    .standardizedFileURL
                    .path
            }

            if isSymbolicLink(atPath: ancestorPath) {
                return nil
            }

            let parentPath = (ancestorPath as NSString).deletingLastPathComponent
            if parentPath == ancestorPath {
                return nil
            }

            missingComponents.insert((ancestorPath as NSString).lastPathComponent, at: 0)
            ancestorPath = parentPath
        }
    }

    private func absoluteFileURL(_ path: String) -> URL? {
        guard !path.isEmpty, (path as NSString).isAbsolutePath else {
            return nil
        }

        return URL(fileURLWithPath: path)
    }

    private func appendPathComponents(_ components: [String], to url: URL) -> URL {
        let path = components.reduce(url.path) { partialPath, component in
            (partialPath as NSString).appendingPathComponent(component)
        }
        return URL(fileURLWithPath: path)
    }

    private func isSymbolicLink(atPath path: String) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil
    }

    private func requiresSudo(_ method: String) -> Bool {
        Set([
            "system.permissions.change",
            "files.delete",
            "apps.install"
        ]).contains(method)
    }
}
