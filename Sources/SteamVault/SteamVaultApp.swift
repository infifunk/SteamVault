import SwiftUI

@main
struct SteamVaultApp: App {
    init() {
        SVCrashLog.beginSession()
        SteamLog.beginAppSession()
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
