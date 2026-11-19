import Foundation
import Testing
@testable import ConversationCore

nonisolated private final class AuthenticationStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let (status, data) = try Self.handler!(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

@MainActor private final class MemoryCredentials: AccountCredentialStorage {
    var account: PasswordAccount?
    var failSave = false
    func load() throws -> PasswordAccount? { account }
    func save(_ account: PasswordAccount) throws {
        if failSave { throw AuthenticationError.message("Storage unavailable") }
        self.account = account
    }
    func delete() throws { account = nil }
}

@Suite(.serialized) @MainActor struct AuthenticationTests {
    private func service() -> ZulipAuthentication {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AuthenticationStub.self]
        return ZulipAuthentication(session: URLSession(configuration: config))
    }

    @Test func normalizesServerAndRejectsUnsafeInputs() throws {
        #expect(try ZulipAuthentication.serverURL(from: " Example.COM/team ").absoluteString == "https://example.com/team/")
        for invalid in ["", "http://example.com", "https://user:pass@example.com", "https://example.com/?x=1", "https://example.com/#topic", "not a host"] {
            #expect(throws: (any Error).self) { try ZulipAuthentication.serverURL(from: invalid) }
        }
    }

    @Test func encodesPasswordWithoutChangingSpecialCharacters() {
        let data = ZulipAuthentication.formData(["password": "a+b &=%é", "username": "a+b@example.com"])
        #expect(String(decoding: data, as: UTF8.self) == "password=a%2Bb%20%26%3D%25%C3%A9&username=a%2Bb%40example.com")
    }

    @Test func exchangesCredentialsAndUsesCanonicalEmail() async throws {
        AuthenticationStub.handler = { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            if request.url!.path.hasSuffix("server_settings") {
                #expect(request.url!.path == "/team/api/v1/server_settings")
                return (200, Data(#"{"result":"success","authentication_methods":{"ldap":true},"require_email_format_usernames":false}"#.utf8))
            }
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
            return (200, Data(#"{"result":"success","email":"canonical@example.com","api_key":"test-key","user_id":42}"#.utf8))
        }
        let account = try await service().signIn(server: "example.com/team", username: "ldap-user", password: "test")
        #expect(account.email == "canonical@example.com")
        #expect(account.apiKey == "test-key")
        #expect(account.userID == 42)
    }

    @Test func rejectsUnsupportedAuthenticationAndEmailFormat() async {
        for settings in [
            #"{"result":"success","authentication_methods":{"password":false},"require_email_format_usernames":true}"#,
            #"{"result":"success","authentication_methods":{"password":true},"require_email_format_usernames":true}"#
        ] {
            AuthenticationStub.handler = { request in
                #expect(request.url!.path.hasSuffix("server_settings"))
                return (200, Data(settings.utf8))
            }
            await #expect(throws: (any Error).self) {
                try await service().signIn(server: "example.com", username: "not-an-email", password: "test")
            }
        }
    }

    @Test func migratesRestoresSwitchesAndSignsOut() throws {
        let name = "XZChatTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(false, forKey: "useMockConnection")
        let storage = MemoryCredentials()
        storage.account = PasswordAccount(serverURL: URL(string: "https://example.com/")!, email: "test@example.com", apiKey: "test", userID: 42)
        let store = ConnectionStore(defaults: defaults, storage: storage)
        #expect(store.mode == .configured)
        store.select(.password)
        #expect(store.client?.baseURL == storage.account?.serverURL)
        #expect(store.currentUserID == 42)
        let restored = ConnectionStore(defaults: defaults, storage: storage)
        #expect(restored.mode == .password)
        #expect(restored.client != nil)
        #expect(restored.currentUserID == 42)
        store.select(.mock)
        #expect(store.client?.useMock == true)
        #expect(store.currentUserID == MockData.currentUserID)
        #expect(storage.account != nil)
        store.signOut()
        #expect(store.mode == .password)
        #expect(store.client == nil)
        #expect(store.currentUserID == nil)
        #expect(storage.account == nil)
    }

    @Test func failedAndCancelledLoginPreserveConnection() async throws {
        let name = "XZChatTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("mock", forKey: "connectionMode")
        AuthenticationStub.handler = { _ in (401, Data(#"{"result":"error","msg":"Invalid credentials"}"#.utf8)) }
        let storage = MemoryCredentials()
        let store = ConnectionStore(defaults: defaults, storage: storage, authentication: service())
        let initial = store.identity
        store.signIn(server: "example.com", username: "test@example.com", password: "test")
        for _ in 0..<200 where store.isSigningIn { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!store.isSigningIn)
        #expect(store.errorMessage != nil)
        #expect(store.identity == initial)
        store.signIn(server: "example.com", username: "test@example.com", password: "test")
        store.select(.configured)
        let selected = store.identity
        try await Task.sleep(for: .milliseconds(50))
        #expect(store.mode == .configured)
        #expect(store.identity == selected)
        #expect(storage.account == nil)
    }

    @Test func loginCommitsOnlyAfterCredentialsAreSaved() async throws {
        AuthenticationStub.handler = { request in
            let json = request.url!.path.hasSuffix("server_settings")
                ? #"{"result":"success","authentication_methods":{"password":true},"require_email_format_usernames":true}"#
                : #"{"result":"success","email":"test@example.com","api_key":"test-key"}"#
            return (200, Data(json.utf8))
        }
        let name = "XZChatTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("mock", forKey: "connectionMode")
        let storage = MemoryCredentials()
        let store = ConnectionStore(defaults: defaults, storage: storage, authentication: service())
        storage.failSave = true
        store.signIn(server: "example.com", username: "test@example.com", password: "test")
        for _ in 0..<200 where store.isSigningIn { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!store.isSigningIn)
        #expect(store.mode == .mock)
        #expect(store.errorMessage != nil)
        storage.failSave = false
        store.signIn(server: "example.com", username: "test@example.com", password: "test")
        for _ in 0..<200 where store.isSigningIn { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!store.isSigningIn)
        #expect(store.mode == .password)
        #expect(storage.account?.apiKey == "test-key")
        #expect(store.client?.useMock == false)
        #expect(store.errorMessage == nil)
    }
}
