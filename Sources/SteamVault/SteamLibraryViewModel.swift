import Foundation
import Combine

@MainActor
final class SteamLibraryViewModel: ObservableObject {
    @Published private(set) var isLoading = false
    @Published private(set) var accountName: String?
    @Published private(set) var errorMessage: String?
    @Published private(set) var supportedApps: [UInt32: SteamAppInfo] = [:]
    @Published private(set) var ownedDLC: [SteamAppInfo] = []
    @Published private(set) var downloadProgress: SteamDownloadProgress?
    @Published private(set) var downloadStatus: String?
    @Published private(set) var activeDownloadAppID: UInt32?

    private var session: SteamSession?
    private var fetcher: SteamLibraryFetcher?
    private var downloadTask: Task<Void, Never>?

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
            let libraryFetcher = try await connectedFetcher()
            let games = try await libraryFetcher.fetchOwnedApps()
            let supportedIDs: Set<UInt32> = [22300, 377160]
            supportedApps = Dictionary(uniqueKeysWithValues: games.filter { supportedIDs.contains($0.appID) }.map { ($0.appID, $0) })
            ownedDLC = libraryFetcher.ownedDLC
            accountName = SteamSignIn.accountName
        } catch {
            errorMessage = SteamSignIn.message(error)
        }
    }

    func startDownload(appID: UInt32) {
        guard activeDownloadAppID == nil else { return }
        guard supportedApps[appID] != nil else {
            downloadStatus = "Steam has not confirmed ownership of this game."
            return
        }
        activeDownloadAppID = appID
        downloadProgress = nil
        downloadStatus = "Preparing Steam depots…"
        downloadTask = Task { await performDownload(appID: appID) }
    }

    func cancelDownload() {
        downloadStatus = "Cancelling… completed chunks will be kept for resume."
        downloadTask?.cancel()
    }

    private func performDownload(appID: UInt32) async {
        defer {
            activeDownloadAppID = nil
            downloadTask = nil
        }
        do {
            let libraryFetcher = try await connectedFetcher()
            guard let app = try await libraryFetcher.fetchInstallInfo(appID: appID) else {
                throw SteamError.depotNotFound(appID)
            }
            let ownedDepots = try await libraryFetcher.ownedDepotIDs()
            guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                throw SteamError.chunkDownloadFailed("The app's Documents folder is unavailable.")
            }
            let folderName = appID == 377160 ? "Fallout 4 [377160]" : "Fallout 3 [22300]"
            let gameRoot = documents.appendingPathComponent("Downloads", isDirectory: true)
                .appendingPathComponent(folderName, isDirectory: true)
            let steamApps = gameRoot.appendingPathComponent("steamapps", isDirectory: true)
            try FileManager.default.createDirectory(at: steamApps, withIntermediateDirectories: true)

            let engine = DepotDownloader(session: session!)
            let destination = try await engine.install(app, steamApps: steamApps, ownedDepots: { ownedDepots }) { [weak self] progress in
                Task { @MainActor in self?.downloadProgress = progress }
            }
            downloadStatus = "Download complete: \(destination.lastPathComponent)"
        } catch is CancellationError {
            downloadStatus = "Download paused. Start it again to resume verified chunks."
        } catch {
            downloadStatus = "Download failed: \(SteamSignIn.message(error))"
        }
    }

    private func connectedFetcher() async throws -> SteamLibraryFetcher {
        let activeSession: SteamSession
        if let session {
            activeSession = session
        } else {
            activeSession = SteamSession()
            session = activeSession
        }
        try await activeSession.connectAndLogin()

        if let fetcher { return fetcher }
        let newFetcher = SteamLibraryFetcher(session: activeSession)
        fetcher = newFetcher
        return newFetcher
    }

    func dlc(for appID: UInt32) -> [SteamAppInfo] {
        guard let app = supportedApps[appID] else { return [] }
        let ids = Set(app.dlcList)
        return ownedDLC.filter { ids.contains($0.appID) }.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func totalDLC(for appID: UInt32) -> Int {
        supportedApps[appID]?.dlcList.count ?? 0
    }
}
