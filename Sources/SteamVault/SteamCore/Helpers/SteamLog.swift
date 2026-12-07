// SPDX-License-Identifier: GPL-3.0-or-later
// SteamVault adapter logger. Never log credentials or authentication payloads.
import Foundation
import OSLog
enum SteamLog {
    private static let logger = Logger(subsystem: "com.infifunk.steamvault", category: "steam")
    static let tracing = false
    static func trace(_ message: @autoclosure () -> String) {
        guard tracing else { return }
        let renderedMessage = message()
        logger.debug("\(renderedMessage, privacy: .private)")
    }
    static func event(_ message: String) {
        logger.info("\(message, privacy: .private)")
    }
}
