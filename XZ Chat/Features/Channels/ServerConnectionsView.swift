import SwiftUI

struct ServerConnectionsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var connection: ConnectionStore
    @State private var selection: ConnectionMode
    @State private var server: String
    @State private var username: String
    @State private var password = ""

    init(connection: ConnectionStore) {
        self.connection = connection
        _selection = State(initialValue: connection.mode)
        _server = State(initialValue: connection.account?.serverURL.absoluteString ?? ZulipConfig.serverURL.absoluteString)
        _username = State(initialValue: connection.account?.email ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Connection", selection: $selection) {
                        Text("Mock data").tag(ConnectionMode.mock)
                        Text("API key from config").tag(ConnectionMode.configured)
                        Text("Password authentication").tag(ConnectionMode.password)
                    }
                    .pickerStyle(.inline)
                }
                if selection == .password {
                    if let account = connection.account {
                        Section("Saved account") {
                            LabeledContent("Server", value: account.serverURL.absoluteString)
                            LabeledContent("Account", value: account.email)
                            Button("Sign Out", role: .destructive) {
                                password = ""
                                connection.signOut()
                            }
                        }
                    }
                    Section(connection.account == nil ? "Sign In" : "Sign In to Another Account") {
                        TextField("Server URL", text: $server)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Email or username", text: $username)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField("Password", text: $password)
                            .textContentType(.password)
                            .onSubmit(signIn)
                        Button(action: signIn) {
                            HStack {
                                Text("Sign In")
                                if connection.isSigningIn { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(connection.isSigningIn || server.isEmpty || username.isEmpty || password.isEmpty)
                    }
                    .disabled(connection.isSigningIn)
                } else if selection == .configured {
                    Section {
                        Text("Uses the server URL, email, and API key in ZulipConfig.")
                            .foregroundStyle(.secondary)
                    }
                }
                if let error = connection.errorMessage {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Server Connections")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: selection) { _, mode in
                password = ""
                connection.cancelLogin()
                connection.errorMessage = nil
                // An unsuccessful new login must not replace the current connection.
                if mode != .password || connection.account != nil { connection.select(mode) }
            }
            .onDisappear {
                password = ""
                connection.cancelLogin()
            }
        }
    }

    private func signIn() {
        guard !connection.isSigningIn, !password.isEmpty else { return }
        connection.signIn(server: server, username: username, password: password)
        password = ""
    }
}
