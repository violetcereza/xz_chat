import SwiftUI

struct ServerConnectionsView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var useMock: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Connection", selection: $useMock) {
                        Text("Mock data").tag(true)
                        Text("Configured server").tag(false)
                    }
                    .pickerStyle(.inline)
                } footer: {
                    Text("Mock data works offline. Configured server uses the server URL, email, and API key in ZulipConfig.")
                }
            }
            .navigationTitle("Server Connections")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
