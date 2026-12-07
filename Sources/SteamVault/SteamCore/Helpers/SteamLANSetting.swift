// SteamVault intentionally disables local-PC peer transfers. Downloads use
// Steam's official content servers only. This compatibility shim keeps the
// upstream optional peer-discovery path dormant without requiring a PC.
enum SteamLANSetting {
    static let enabled = false
    static let localClientID: UInt64 = 0
    static var host: String = ""
    static var peerClientID: UInt64 = 0
    static var lastHost: String = ""
}
