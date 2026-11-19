import SwiftUI

@MainActor @Observable
final class ConnectionStore {
    private(set) var mode: ConnectionMode
    private(set) var account: PasswordAccount?
    private(set) var client: ZulipClient?
    private(set) var currentUserID: Int?
    private(set) var identity = UUID()
    private(set) var isSigningIn = false
    var errorMessage: String?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let storage: any AccountCredentialStorage
    @ObservationIgnored private let authentication: ZulipAuthentication
    @ObservationIgnored private var loginTask: Task<Void, Never>?
    @ObservationIgnored private var loginID: UUID?

    init(defaults: UserDefaults = .standard,
         storage: (any AccountCredentialStorage)? = nil,
         authentication: ZulipAuthentication? = nil) {
        self.defaults = defaults
        self.storage = storage ?? AccountKeychain()
        self.authentication = authentication ?? ZulipAuthentication()
        if let raw = defaults.string(forKey: "connectionMode"), let saved = ConnectionMode(rawValue: raw) {
            mode = saved
        } else {
            let mock = defaults.object(forKey: "useMockConnection") as? Bool ?? ZulipConfig.useMockData
            if let savedAccount = try? (storage ?? AccountKeychain()).load(), savedAccount != nil {
                mode = .password
            } else {
                mode = .mock
            }
            defaults.set(mode.rawValue, forKey: "connectionMode")
        }
        do { account = try self.storage.load() }
        catch { errorMessage = "Unable to restore the saved account. Sign in again or choose another connection." }
        rebuildClient()
    }

    func select(_ mode: ConnectionMode) {
        cancelLogin()
        self.mode = mode
        defaults.set(mode.rawValue, forKey: "connectionMode")
        errorMessage = nil
        rebuildClient()
    }

    func signIn(server: String, username: String, password: String) {
        cancelLogin()
        let id = UUID()
        loginID = id
        isSigningIn = true
        errorMessage = nil
        loginTask = Task {
            do {
                let account = try await authentication.signIn(server: server, username: username, password: password)
                try Task.checkCancellation()
                guard loginID == id else { return }
                try storage.save(account)
                self.account = account
                mode = .password
                defaults.set(mode.rawValue, forKey: "connectionMode")
                rebuildClient()
            } catch {
                guard loginID == id, !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
            guard loginID == id else { return }
            isSigningIn = false
            loginTask = nil
            loginID = nil
        }
    }

    func cancelLogin() {
        loginID = nil
        loginTask?.cancel()
        loginTask = nil
        isSigningIn = false
    }

    func signOut() {
        cancelLogin()
        do {
            try storage.delete()
            account = nil
            select(.password)
        } catch { errorMessage = error.localizedDescription }
    }

    func credentialsRejected(for identity: UUID) {
        guard self.identity == identity, mode == .password else { return }
        signOut()
        errorMessage = "Your saved login is no longer valid. Please sign in again."
    }

    /// Resolve once per connection, before exposing conversations. Older servers may omit user_id at login.
    func resolveCurrentUserID() async throws {
        guard currentUserID == nil, let client else { return }
        let identity = identity
        let userID = try await client.currentUserID()
        try Task.checkCancellation()
        guard self.identity == identity else { return }
        currentUserID = userID
        if mode == .password, var saved = account {
            saved.userID = userID
            account = saved
            do { try storage.save(saved) }
            catch { errorMessage = error.localizedDescription }
        }
    }

    private func rebuildClient() {
        currentUserID = mode == .mock ? MockData.currentUserID : account?.userID
        switch mode {
        case .mock:
            client = ZulipClient(baseURL: ZulipConfig.serverURL, email: ZulipConfig.email,
                                 apiKey: ZulipConfig.apiKey, useMock: true)
        case .password:
            client = account.map {
                ZulipClient(baseURL: $0.serverURL, email: $0.email, apiKey: $0.apiKey, useMock: false)
            }
        }
        identity = UUID()
    }
}

