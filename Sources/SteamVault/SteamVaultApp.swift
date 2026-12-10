import SwiftUI
import UIKit

@main
struct SteamVaultApp: App {
    @UIApplicationDelegateAdaptor(SteamVaultAppDelegate.self) private var appDelegate

    init() {
        SVCrashLog.beginSession()
        SteamLog.beginAppSession()
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}


final class SteamVaultAppDelegate: NSObject, UIApplicationDelegate {
    func applicationWillTerminate(_ application: UIApplication) {
        SVCrashLog.markCleanTermination()
    }
}
