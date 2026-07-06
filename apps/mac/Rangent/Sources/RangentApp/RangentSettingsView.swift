import SwiftUI

struct RangentSettingsView: View {
    @ObservedObject var model: RangentAppModel

    var body: some View {
        Form {
            Section("Runtime") {
                LabeledContent("Bridge Socket", value: bridgeSocketPath)
                LabeledContent("Evidence Folder", value: model.evidenceDirectory.path)
                LabeledContent("AI Gateway", value: model.aiGatewayConfigured ? "Configured" : "Missing")
                LabeledContent("Eve Host", value: model.eveHostStatus.title)
            }

            Section("Permissions") {
                Toggle("Accessibility", isOn: .constant(model.permissions.accessibilityTrusted))
                    .disabled(true)
                Toggle("Screen Recording", isOn: .constant(model.permissions.screenRecordingGranted))
                    .disabled(true)
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .frame(width: 480)
        .task {
            model.refresh()
        }
    }
}
