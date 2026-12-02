import Foundation

public struct RGLocalAutoReplyConfig: Codable, Equatable {
    public var enabled: Bool
    public var greetingMessage: String
    public var awayMessage: String
    public var cooldownMinutes: Int32
    public var privateChatsOnly: Bool

    public init(
        enabled: Bool = false,
        greetingMessage: String = "",
        awayMessage: String = "",
        cooldownMinutes: Int32 = 60,
        privateChatsOnly: Bool = true
    ) {
        self.enabled = enabled
        self.greetingMessage = greetingMessage
        self.awayMessage = awayMessage
        self.cooldownMinutes = max(1, cooldownMinutes)
        self.privateChatsOnly = privateChatsOnly
    }
}

/// Manages local Telegram Business-style greeting and away auto-replies per account.
public final class RGLocalAutoReplyManager {
    public static let shared = RGLocalAutoReplyManager()
    private static let configKey = "Regram.LocalAutoReply.Config.v1"
    private let defaults: UserDefaults
    private let lock = NSLock()
    private var lastReplyTimestamps: [String: TimeInterval] = [:]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func config(accountId: Int64) -> RGLocalAutoReplyConfig {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let data = self.defaults.data(forKey: Self.configKey),
              let all = try? JSONDecoder().decode([String: RGLocalAutoReplyConfig].self, from: data),
              let found = all[String(accountId)] else {
            return RGLocalAutoReplyConfig()
        }
        return found
    }

    public func setConfig(_ config: RGLocalAutoReplyConfig, accountId: Int64) {
        self.lock.lock()
        defer { self.lock.unlock() }
        var all: [String: RGLocalAutoReplyConfig] = [:]
        if let data = self.defaults.data(forKey: Self.configKey),
           let decoded = try? JSONDecoder().decode([String: RGLocalAutoReplyConfig].self, from: data) {
            all = decoded
        }
        all[String(accountId)] = config
        if let encoded = try? JSONEncoder().encode(all) {
            self.defaults.set(encoded, forKey: Self.configKey)
        }
    }

    public func shouldAutoReply(accountId: Int64, peerId: Int64, now: TimeInterval = Date().timeIntervalSince1970) -> String? {
        let cfg = self.config(accountId: accountId)
        guard cfg.enabled else { return nil }
        let message = cfg.awayMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        let greeting = cfg.greetingMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        let replyText = !message.isEmpty ? message : greeting
        guard !replyText.isEmpty else { return nil }

        let key = "\(accountId):\(peerId)"
        self.lock.lock()
        defer { self.lock.unlock() }
        let cooldownSeconds = TimeInterval(max(1, cfg.cooldownMinutes)) * 60.0
        if let last = self.lastReplyTimestamps[key], (now - last) < cooldownSeconds {
            return nil
        }
        self.lastReplyTimestamps[key] = now
        return replyText
    }
}
