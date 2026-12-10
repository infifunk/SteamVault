import SwiftUI

@main
struct SteamVaultApp: App {
    init() {
        SteamLog.beginAppSession()
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
