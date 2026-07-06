import AppKit
import SwiftUI

struct RangentMenuView: View {
    @ObservedObject var model: RangentAppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HeaderSection(model: model)
            PermissionSection(model: model)
            RuntimeSection(model: model)
            ActionSection(model: model)
        }
        .padding(16)
        .frame(width: 360)
        .task {
            model.refresh()
        }
    }
}

private struct HeaderSection: View {
    @ObservedObject var model: RangentAppModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: model.menuBarSystemImage)
                .font(.system(size: 26, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(statusColor)
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 4) {
                Text("Rangent")
                    .font(.headline)
                Text(model.overallStatusTitle)
                    .font(.subheadline.weight(.semibold))
                Text(model.overallStatusDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    private var statusColor: Color {
        switch model.overallStatusTitle {
        case "Ready":
            return .green
        case "Needs Permissions", "Missing AI Key":
            return .orange
        default:
            return .red
        }
    }
}

private struct PermissionSection: View {
    @ObservedObject var model: RangentAppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Permissions")
            StatusRow(
                title: "Accessibility",
                isHealthy: model.permissions.accessibilityTrusted,
                actionTitle: "Open"
            ) {
                model.openAccessibilitySettings()
            }
            StatusRow(
                title: "Screen Recording",
                isHealthy: model.permissions.screenRecordingGranted,
                actionTitle: "Open"
            ) {
                model.openScreenRecordingSettings()
            }
        }
    }
}

private struct RuntimeSection: View {
    @ObservedObject var model: RangentAppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Runtime")
            StatusRow(
                title: "Mac Bridge",
                detail: model.bridgeState.title,
                isHealthy: model.bridgeState.isReady
            )
            StatusRow(
                title: "AI Gateway",
                detail: model.aiGatewayConfigured ? "Configured" : "Missing",
                isHealthy: model.aiGatewayConfigured
            )
            StatusRow(
                title: "Eve Host",
                detail: model.eveHostStatus.detail,
                isHealthy: model.eveHostStatus.isHealthy
            )
        }
    }
}

private struct ActionSection: View {
    @ObservedObject var model: RangentAppModel

    var body: some View {
        VStack(spacing: 10) {
            Divider()

            HStack(spacing: 8) {
                Button {
                    model.refresh()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }

                Button {
                    model.openEvidenceDirectory()
                } label: {
                    Label("Evidence", systemImage: "folder")
                }

                Spacer(minLength: 0)

                Button("Quit") {
                    NSApp.terminate(nil)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Text("Last checked \(model.lastRefreshed.formatted(date: .omitted, time: .standard))")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct StatusRow: View {
    let title: String
    var detail: String?
    let isHealthy: Bool
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isHealthy ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(isHealthy ? .green : .orange)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .controlSize(.mini)
            }
        }
        .frame(minHeight: 24)
    }
}

private struct SectionTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title.uppercased())
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}
