import Foundation

private let defaultEnvironmentDevLeaseTTL: TimeInterval = 3_600

public func makeEnvironmentDevLeaseResolver(
    environment: [String: String] = ProcessInfo.processInfo.environment,
    now: @escaping @Sendable () -> Date = Date.init
) -> @Sendable (String) -> Lease? {
    guard let leaseId = nonEmpty(environment["RANGENT_DEV_LEASE_ID"]) else {
        return { _ in nil }
    }

    let allowedMethods = parseCommaSeparated(environment["RANGENT_DEV_LEASE_ALLOWED_METHODS"])
    guard !allowedMethods.isEmpty else {
        return { _ in nil }
    }

    let allowedApps = parseCommaSeparated(environment["RANGENT_DEV_LEASE_ALLOWED_APPS"])
    let allowedPathRoots = parsePathRoots(environment["RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS"])
    let ttl = parseTTL(environment["RANGENT_DEV_LEASE_TTL_SECONDS"])
    let expiresAt = Date(timeInterval: ttl, since: now())

    return { requestedLeaseId in
        guard requestedLeaseId == leaseId else {
            return nil
        }

        return Lease(
            id: leaseId,
            mode: .normal,
            subject: "environment dev lease",
            intent: "Allow scoped local development smoke checks from environment dev lease configuration.",
            allowedMethods: allowedMethods,
            allowedApps: allowedApps,
            allowedPathRoots: allowedPathRoots,
            createdFromTranscript: "environment dev lease configured through RANGENT_DEV_LEASE_* variables.",
            expiresAt: expiresAt,
            revoked: false
        )
    }
}

private func parseCommaSeparated(_ value: String?) -> Set<String> {
    guard let value else {
        return []
    }

    return Set(value
        .split(separator: ",")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty })
}

private func parsePathRoots(_ value: String?) -> Set<String> {
    guard let value else {
        return []
    }

    return Set(value
        .split(separator: ":", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .map { NSString(string: $0).expandingTildeInPath })
}

private func parseTTL(_ value: String?) -> TimeInterval {
    guard let value,
          let ttl = TimeInterval(value),
          ttl > 0
    else {
        return defaultEnvironmentDevLeaseTTL
    }

    return ttl
}

private func nonEmpty(_ value: String?) -> String? {
    guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
          !value.isEmpty
    else {
        return nil
    }

    return value
}
