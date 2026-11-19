import SwiftUI

@MainActor @Observable
final class ConnectionStore {
    private(set) var mode: ConnectionMode
    private(set) var account: PasswordAccount?
    private(set) var client: ZulipClient?
    private(set) var identity = UUID()
    private(set) var isSigningIn = false
    var errorMessage: String?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let storage: any AccountCredentialStorage
    @ObservationIgnored private let authentication: ZulipAuthentication
    @ObservationIgnored private var loginTask: Task<Void, Never>?
    @ObservationIgnored private var loginID: UUID?

    init(defaults: UserDefaults = .standard,
         storage: any AccountCredentialStorage = AccountKeychain(),
         authentication: ZulipAuthentication = ZulipAuthentication()) {
        self.defaults = defaults
        self.storage = storage
        self.authentication = authentication
        if let raw = defaults.string(forKey: "connectionMode"), let saved = ConnectionMode(rawValue: raw) {
            mode = saved
        } else {
            let mock = defaults.object(forKey: "useMockConnection") as? Bool ?? ZulipConfig.useMockData
            mode = mock ? .mock : .configured
            defaults.set(mode.rawValue, forKey: "connectionMode")
        }
        do { account = try storage.load() }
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

    private func rebuildClient() {
        switch mode {
        case .mock, .configured:
            client = ZulipClient(baseURL: ZulipConfig.serverURL, email: ZulipConfig.email,
                                 apiKey: ZulipConfig.apiKey, useMock: mode == .mock)
        case .password:
            client = account.map {
                ZulipClient(baseURL: $0.serverURL, email: $0.email, apiKey: $0.apiKey, useMock: false)
            }
        }
        identity = UUID()
    }
}
