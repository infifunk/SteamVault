import Foundation
import Combine

@MainActor
final class SteamLibraryViewModel: ObservableObject {
    @Published private(set) var isLoading = false
    @Published private(set) var accountName: String?
    @Published private(set) var errorMessage: String?
    @Published private(set) var supportedApps: [UInt32: SteamAppInfo] = [:]
    @Published private(set) var ownedDLC: [SteamAppInfo] = []

    private var session: SteamSession?
    private var fetcher: SteamLibraryFetcher?

    func refresh() async {
        guard SteamSignIn.isSignedIn else {
            accountName = nil
            supportedApps = [:]
            ownedDLC = []
            errorMessage = nil
            return
        }
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let activeSession: SteamSession
            if let session {
                activeSession = session
            } else {
                activeSession = SteamSession()
                session = activeSession
            }
            try await activeSession.connectAndLogin()
            let libraryFetcher: SteamLibraryFetcher
            if let fetcher {
                libraryFetcher = fetcher
            } else {
                libraryFetcher = SteamLibraryFetcher(session: activeSession)
                fetcher = libraryFetcher
            }
            let games = try await libraryFetcher.fetchOwnedApps()
            let supportedIDs: Set<UInt32> = [22300, 377160]
            supportedApps = Dictionary(uniqueKeysWithValues: games.filter { supportedIDs.contains($0.appID) }.map { ($0.appID, $0) })
            ownedDLC = libraryFetcher.ownedDLC
            accountName = SteamSignIn.accountName
        } catch {
            errorMessage = SteamSignIn.message(error)
        }
    }

    func dlc(for appID: UInt32) -> [SteamAppInfo] {
        guard let app = supportedApps[appID] else { return [] }
        let ids = Set(app.dlcList)
        return ownedDLC.filter { ids.contains($0.appID) }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func totalDLC(for appID: UInt32) -> Int {
        supportedApps[appID]?.dlcList.count ?? 0
    }
}
