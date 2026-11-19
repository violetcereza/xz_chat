import SwiftUI

struct ServerConnectionsView: View {
    let channelList: ChannelListView
    @Environment(\.dismiss) private var dismiss
    @Bindable var connection: ConnectionStore
    @State private var selection: ConnectionMode
    @State private var server: String
    @State private var username: String
    @State private var password = ""

    init(channelList: ChannelListView) {
        self.channelList = channelList
        self.connection = channelList.connection
        _selection = State(initialValue: channelList.connection.mode)
        _server = State(initialValue: channelList.connection.account?.serverURL.absoluteString ?? ZulipConfig.serverURL.absoluteString)
        _username = State(initialValue: channelList.connection.account?.email ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Connection", selection: $selection) {
                        Text("Demo").tag(ConnectionMode.mock)
                        // Text("API key").tag(ConnectionMode.configured)
                        Text("Password").tag(ConnectionMode.password)
                    }
                    .pickerStyle(.segmented)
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
                    } else {
                        Section("Sign In") {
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
                    Button("Done") {
                        if selection == .password && connection.account == nil {
                            signIn()
                        } else {
                            dismiss()
                        }
                        Task{ await channelList.loadChannels() }
                    }
                }
            }
            .onChange(of: connection.isSigningIn) { _, signingIn in
                guard !signingIn else { return }
                if connection.account != nil && connection.mode == .password {
                    dismiss()
                }
            }
            .onChange(of: selection) { _, mode in
                password = ""
                connection.cancelLogin()
                connection.errorMessage = nil
                // An unsuccessful new login must not replace the current connection.
                if mode == .mock || (mode == .password && connection.account != nil) { connection.select(mode) }
            }
            .onDisappear {
                password = ""
                connection.cancelLogin()
            }
        }
    }

    private func signIn() {
        guard !connection.isSigningIn else { return }
        guard !password.isEmpty else {
            connection.errorMessage = "Enter your password."
            return
        }
        connection.signIn(server: server, username: username, password: password)
        password = ""
    }
}
