import Foundation

struct PasswordAccount: Codable {
    let serverURL: URL
    let email: String
    let apiKey: String
    var userID: Int? = nil
}

enum ConnectionMode: String, CaseIterable {
    case mock, configured, password
}

enum AuthenticationError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): text }
    }
}

/// Passwords are exchanged once for an API key, never used for subsequent API requests.
struct ZulipAuthentication {
    var session: URLSession = .shared

    static func serverURL(from input: String) throws -> URL {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard !trimmed.isEmpty, !trimmed.contains(where: { $0.isWhitespace }),
              var parts = URLComponents(string: address),
              parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil else {
            throw AuthenticationError.message("Enter a valid HTTPS server URL without credentials, a query, or a fragment.")
        }
        parts.scheme = "https"
        parts.host = host.lowercased()
        if !parts.path.hasSuffix("/") { parts.path += "/" }
        guard let url = parts.url else {
            throw AuthenticationError.message("Enter a valid server URL.")
        }
        return url
    }

    func signIn(server: String, username: String, password: String) async throws -> PasswordAccount {
        let url = try Self.serverURL(from: server)
        let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty, !password.isEmpty else {
            throw AuthenticationError.message("Enter your username and password.")
        }
        let settingsRequest = URLRequest(url: url.appendingPathComponent("api/v1/server_settings"))
        let settings: ServerSettings = try await response(for: settingsRequest)
        guard settings.authentication_methods["password"] == true || settings.authentication_methods["ldap"] == true else {
            throw AuthenticationError.message("This server does not support password login. Use the API key from config instead.")
        }
        if settings.require_email_format_usernames {
            let pieces = username.split(separator: "@", omittingEmptySubsequences: false)
            guard pieces.count == 2, pieces.allSatisfy({ !$0.isEmpty }),
                  !username.contains(where: { $0.isWhitespace }) else {
                throw AuthenticationError.message("This server requires an email address as your username.")
            }
        }
        try Task.checkCancellation()
        var request = URLRequest(url: url.appendingPathComponent("api/v1/fetch_api_key"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formData(["username": username, "password": password])
        let credentials: Credentials = try await response(for: request)
        guard !credentials.email.isEmpty, !credentials.api_key.isEmpty else {
            throw AuthenticationError.message("The server returned incomplete login credentials.")
        }
        try Task.checkCancellation()
        return PasswordAccount(serverURL: url, email: credentials.email, apiKey: credentials.api_key, userID: credentials.user_id)
    }

    static func formData(_ fields: [String: String]) -> Data {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let encoded = fields.sorted { $0.key < $1.key }.map {
            ($0.key.addingPercentEncoding(withAllowedCharacters: allowed) ?? "") + "="
                + ($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
        }.joined(separator: "&")
        return Data(encoded.utf8)
    }

    private func response<T: Decodable>(for request: URLRequest) async throws -> T {
        // Do not forward passwords to another host or follow HTTPS downgrades.
        let (data, response) = try await session.data(for: request, delegate: AuthenticationRedirectPolicy())
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let envelope = try? JSONDecoder().decode(Envelope.self, from: data)
        guard (200..<300).contains(http.statusCode), envelope?.result == "success" else {
            let message: String
            switch http.statusCode {
            case 401, 403: message = "Sign-in failed. Check your username and password."
            case 429: message = "Too many attempts. Wait a moment before trying again."
            case 300..<400: message = "The server redirected this request. Enter the organization’s final HTTPS URL."
            default: message = envelope?.msg ?? "Unable to sign in. Check the server address and try again."
            }
            throw AuthenticationError.message(message)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw AuthenticationError.message("This server returned an unexpected response.") }
    }

    private struct Envelope: Decodable { let result: String; let msg: String? }
    private struct ServerSettings: Decodable {
        let authentication_methods: [String: Bool]
        let require_email_format_usernames: Bool
    }
    private struct Credentials: Decodable { let email: String; let api_key: String; let user_id: Int? }
}

private final class AuthenticationRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
