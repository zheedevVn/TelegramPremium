import Foundation

public struct RGChatPreferences: Codable, Equatable {
    public var formatting: String?
    public var panguSpacing: Bool?
    /// Nil inherits the account's automatic ad filter; false disables it for this channel only.
    public var adFiltering: Bool?
    public var customAccentColorName: String?
    public var customWallpaperNote: String?
    public init(formatting: String? = nil, panguSpacing: Bool? = nil, adFiltering: Bool? = nil, customAccentColorName: String? = nil, customWallpaperNote: String? = nil) {
        self.formatting = formatting
        self.panguSpacing = panguSpacing
        self.adFiltering = adFiltering
        self.customAccentColorName = customAccentColorName
        self.customWallpaperNote = customWallpaperNote
    }
    public var isEmpty: Bool {
        self.formatting == nil && self.panguSpacing == nil && self.adFiltering == nil && self.customAccentColorName == nil && self.customWallpaperNote == nil
    }
    public static func key(accountId: Int64, peerId: Int64) -> String { "\(accountId):\(peerId)" }
}
