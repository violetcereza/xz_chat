//
//  ZulipClient.swift
//  XZ Chat
//
//  Models and a thin REST client for the Zulip API.
//

import Foundation

struct Channel: Decodable, Identifiable, Hashable {
    let stream_id: Int
    let name: String
    let color: String?
    var id: Int { stream_id }
}

struct Topic: Decodable, Identifiable, Hashable {
    let name: String
    let max_id: Int
    var id: String { name }
}

struct Message: Decodable, Identifiable, Equatable {
    let id: Int
    let sender_full_name: String
    let sender_id: Int
    let content: String
    let timestamp: Int
    let subject: String?   // topic name
    let avatar_url: String?
}

final class ZulipClient {
    let baseURL: URL
    /// When true, methods return offline MockData instead of calling the API.
    let useMock: Bool
    private let authHeader: String

    init(baseURL: URL, email: String, apiKey: String,
         useMock: Bool = ZulipConfig.useMockData) {
        self.baseURL = baseURL
        self.useMock = useMock
        self.authHeader = "Basic " + Data("\(email):\(apiKey)".utf8).base64EncodedString()
    }

    private func request(_ method: String, _ path: String,
                         params: [String: String] = [:]) async throws -> Data {
        var comps = URLComponents(url: baseURL.appendingPathComponent("api/v1/\(path)"),
                                  resolvingAgainstBaseURL: false)!
        var req: URLRequest
        let items = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        if method == "GET" {
            comps.queryItems = items
            req = URLRequest(url: comps.url!)
        } else {
            req = URLRequest(url: comps.url!)
            var form = URLComponents(); form.queryItems = items
            req.httpBody = form.percentEncodedQuery?.data(using: .utf8)
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        req.httpMethod = method
        req.setValue(authHeader, forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    func currentUserID() async throws -> Int {
        if useMock { return MockData.currentUserID }
        struct Profile: Decodable { let user_id: Int }
        let data = try await request("GET", "users/me")
        return try JSONDecoder().decode(Profile.self, from: data).user_id
    }

    func channels() async throws -> [Channel] {
        if useMock { await mockDelay(); return MockStore.shared.channels() }
        struct R: Decodable { let subscriptions: [Channel] }
        let d = try await request("GET", "users/me/subscriptions")
        return try JSONDecoder().decode(R.self, from: d).subscriptions
            .sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    func topics(in channelID: Int) async throws -> [Topic] {
        if useMock { await mockDelay(); return MockStore.shared.topics(in: channelID) }
        struct R: Decodable { let topics: [Topic] }
        let d = try await request("GET", "users/me/\(channelID)/topics")
        return try JSONDecoder().decode(R.self, from: d).topics
    }

    /// Pass topic = nil for the whole channel feed.
    func messages(channel: String, topic: String?, count: Int = 50) async throws -> [Message] {
        if useMock {
            await mockDelay()
            return MockStore.shared.messages(channel: channel, topic: topic, count: count)
        }
        struct R: Decodable { let messages: [Message] }
        var narrow: [[String: String]] = [["operator": "stream", "operand": channel]]
        if let topic { narrow.append(["operator": "topic", "operand": topic]) }
        let narrowJSON = String(data: try JSONSerialization.data(withJSONObject: narrow),
                                encoding: .utf8)!
        let d = try await request("GET", "messages", params: [
            "anchor": "newest",
            "num_before": String(count),
            "num_after": "0",
            "narrow": narrowJSON,
            "apply_markdown": "false",
        ])
        return try JSONDecoder().decode(R.self, from: d).messages
    }

    /// Load a complete channel interval so collapsed counts don't omit messages
    /// between the selected topic's messages.
    func channelContext(channel: String, startingAt firstID: Int) async throws -> [Message] {
        if useMock {
            return MockStore.shared.messages(channel: channel, topic: nil, count: Int.max)
                .filter { $0.id >= firstID }
        }
        struct Page: Decodable {
            let messages: [Message]
            let found_newest: Bool
        }
        let narrow = String(decoding: try JSONSerialization.data(withJSONObject: [
            ["operator": "stream", "operand": channel]
        ]), as: UTF8.self)
        var result: [Message] = []
        var anchor = firstID
        var includeAnchor = true
        while true {
            try Task.checkCancellation()
            let data = try await request("GET", "messages", params: [
                "anchor": String(anchor), "include_anchor": String(includeAnchor),
                "num_before": "0", "num_after": "1000",
                "narrow": narrow, "apply_markdown": "false"
            ])
            let page = try JSONDecoder().decode(Page.self, from: data)
            result.append(contentsOf: page.messages)
            guard !page.found_newest, let last = page.messages.last,
                  last.id > anchor else { break }
            anchor = last.id
            includeAnchor = false
        }
        return result
    }

    func send(channel: String, topic: String, content: String) async throws {
        if useMock {
            await mockDelay()
            MockStore.shared.send(channel: channel, topic: topic, content: content)
            return
        }
        _ = try await request("POST", "messages", params: [
            "type": "stream", "to": channel, "topic": topic, "content": content,
        ])
    }

    /// Small fake latency so loading states look realistic in mock mode.
    private func mockDelay() async {
        try? await Task.sleep(for: .milliseconds(150))
    }
}
