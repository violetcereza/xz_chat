//
//  ZulipConfig.swift
//  XZ Chat
//
//  Prototype-only configuration. Don't commit real keys; replace with
//  Keychain + a login screen later.
//

import Foundation

enum ZulipConfig {
    /// App-wide debug flag. When true, ZulipClient serves offline sample data
    /// from MockData instead of calling the Zulip API. Sending a message in
    /// mock mode just appends it to the in-memory mock conversation.
    static let useMockData = true

    // Real server credentials (used only when useMockData == false).
    // Get your API key in Zulip web: Settings → Account & privacy → Manage your API key.
    static let serverURL = URL(string: "https://everdark.zulipchat.com")!
    static let email = "violet@clarkberg.org"
    static let apiKey = "pzxOX6XbyFHnsIea1WU7uRDntUw0NtRx"
}
