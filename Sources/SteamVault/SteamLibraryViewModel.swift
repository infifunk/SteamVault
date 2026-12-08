import Foundation
import Combine

@MainActor
final class SteamLibraryViewModel: ObservableObject {
    @Published private(set) var isLoading = false
    @Published private(set) var accountName: String?
    @Published private(set) var errorMessage: String?
    @Published private(set) var libraryApps: [SteamAppInfo] = []
    @Published private(set) var supportedApps: [UInt32: SteamAppInfo] = [:]
    @Published private(set) var ownedDLC: [SteamAppInfo] = []
    @Published private(set) var enabledDLCByGame: [UInt32: Set<UInt32>] = [:]
    @Published private(set) var downloadProgress: SteamDownloadProgress?
    @Published private(set) var downloadStatus: String?
    @Published private(set) var activeDownloadAppID: UInt32?
    @Published private(set) var lastDownloadAppID: UInt32?
    @Published private(set) var isDownloadPaused = false
    @Published private(set) var isDownloadCompleted = false
    @Published private(set) var verificationMessage: String?

    private var session: SteamSession?
    private var fetcher: SteamLibraryFetcher?
    private var downloadTask: Task<Void, Never>?

    func refresh() async {
        guard SteamSignIn.isSignedIn else {
            accountName = nil
            libraryApps = []
            supportedApps = [:]
            ownedDLC = []
            enabledDLCByGame = [:]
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
            let ordered = games.sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            libraryApps = ordered
            supportedApps = Dictionary(uniqueKeysWithValues: ordered.map { ($0.appID, $0) })
            ownedDLC = libraryFetcher.ownedDLC
            enabledDLCByGame = Dictionary(uniqueKeysWithValues: ordered.map { game in
                let owned = Set(ownedDLCIDs(for: game))
                return (game.appID, owned.subtracting(SteamDLC.offApps(Int(game.appID))))
            })
            accountName = SteamSignIn.accountName
        } catch {
            errorMessage = SteamSignIn.message(error)
        }
    }

    func dlc(for appID: UInt32) -> [SteamAppInfo] {
        guard let app = supportedApps[appID] else { return [] }
        let ids = Set(app.knownDLC)
        return ownedDLC.filter { ids.contains($0.appID) || $0.parentID == appID }.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private func ownedDLCIDs(for app: SteamAppInfo) -> [UInt32] {
        dlc(for: app.appID).map(\.appID)
    }

    func isDLCEnabled(_ dlcID: UInt32, for appID: UInt32) -> Bool {
        enabledDLCByGame[appID]?.contains(dlcID) ?? true
    }

    func setDLCEnabled(_ enabled: Bool, dlcID: UInt32, for appID: UInt32) {
        guard dlc(for: appID).contains(where: { $0.appID == dlcID }) else { return }
        SteamDLC.setOn(Int(dlcID), enabled, for: Int(appID))
        var selected = enabledDLCByGame[appID] ?? Set(dlc(for: appID).map(\.appID))
        if enabled { selected.insert(dlcID) } else { selected.remove(dlcID) }
        enabledDLCByGame[appID] = selected
    }

    func startDownload(appID: UInt32) {
        guard activeDownloadAppID == nil else { return }
        guard let app = supportedApps[appID] else {
            downloadStatus = "This app is not present in the current Steam library."
            return
        }
        guard app.installableOnWindows else {
            downloadStatus = "This title does not publish a supported Windows depot for the current installer."
            return
        }
        let selectedDLC = enabledDLCByGame[appID] ?? Set(ownedDLCIDs(for: app))
        if lastDownloadAppID != appID { downloadProgress = SteamDownloadProgress() }
        isDownloadCompleted = false
        verificationMessage = nil
        activeDownloadAppID = appID
        lastDownloadAppID = appID
        isDownloadPaused = false
        downloadStatus = "Preparing Steam depots…"
        downloadTask = Task { await performDownload(appID: appID, selectedDLC: selectedDLC) }
    }

    func pauseDownload() {
        guard activeDownloadAppID != nil else { return }
        isDownloadPaused = true
        downloadStatus = "Pausing… completed chunks will be kept for resume."
        downloadTask?.cancel()
    }

    func cancelDownload() {
        pauseDownload()
    }

    func resumeDownload() {
        guard isDownloadPaused, activeDownloadAppID == nil,
              let appID = lastDownloadAppID else { return }
        startDownload(appID: appID)
    }

    private func performDownload(appID: UInt32, selectedDLC: Set<UInt32>) async {
        defer {
            activeDownloadAppID = nil
            downloadTask = nil
        }
        do {
            let libraryFetcher = try await connectedFetcher()
            guard var app = try await libraryFetcher.fetchInstallInfo(appID: appID) else {
                throw SteamError.depotNotFound(appID)
            }
            app.dlcOff = Set(ownedDLCIDs(for: app)).subtracting(selectedDLC)
            let ownedDepots = try await libraryFetcher.ownedDepotIDs()
            guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                throw SteamError.chunkDownloadFailed("The app's Documents folder is unavailable.")
            }
            let installName = SteamInstallFiles.safeFolderName(app.installDir.isEmpty ? app.name : app.installDir)
            let folderName = "\(installName) [\(appID)]"
            let gameRoot = documents.appendingPathComponent("Downloads", isDirectory: true)
                .appendingPathComponent(folderName, isDirectory: true)
            let steamApps = gameRoot.appendingPathComponent("steamapps", isDirectory: true)
            try FileManager.default.createDirectory(at: steamApps, withIntermediateDirectories: true)

            let engine = DepotDownloader(session: session!)
            let destination = try await engine.install(app, steamApps: steamApps,
                                                        ownedDepots: { ownedDepots },
                                                        selectedDLC: selectedDLC) { [weak self] progress in
                Task { @MainActor in self?.downloadProgress = progress }
            }

            // Most DLC is represented by depots tagged to the parent game.
            // Some publishers instead put the DLC payload in the DLC app's
            // own product info. Download those as their own Steam app package
            // into the same library; its own installDir and appmanifest are
            // preserved exactly as Steam metadata describes them.
            let separateDLCApps = dlc(for: appID).filter { item in
                selectedDLC.contains(item.appID) &&
                !app.depots.contains(where: { $0.dlcAppID == item.appID }) &&
                !item.depots.isEmpty
            }
            var skippedDLC: [String] = []
            for ownedDLCApp in separateDLCApps {
                try Task.checkCancellation()
                guard let dlcApp = try await libraryFetcher.fetchInstallInfo(appID: ownedDLCApp.appID) else {
                    skippedDLC.append(ownedDLCApp.name)
                    continue
                }
                guard !dlcApp.installDepots().isEmpty else {
                    skippedDLC.append(ownedDLCApp.name)
                    continue
                }
                downloadStatus = "Downloading DLC package: \(dlcApp.name)"
                _ = try await engine.install(dlcApp, steamApps: steamApps,
                                             ownedDepots: { ownedDepots },
                                             selectedDLC: []) { [weak self] progress in
                    Task { @MainActor in self?.downloadProgress = progress }
                }
            }
            if skippedDLC.isEmpty {
                isDownloadPaused = false
                downloadStatus = "Download complete: \(destination.lastPathComponent)"
            } else {
                downloadStatus = "Game downloaded. DLC without a Windows depot was skipped: \(skippedDLC.joined(separator: ", "))"
            }
        } catch is CancellationError {
            isDownloadCompleted = false
            isDownloadPaused = true
            downloadStatus = "Paused. Resume to continue from verified chunks."
        } catch {
            isDownloadCompleted = false
            isDownloadPaused = false
            downloadStatus = "Download failed: \(SteamSignIn.message(error))"
        }
    }

    private func gameRootURL(appID: UInt32) -> URL? {
        guard let app = supportedApps[appID],
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let installName = SteamInstallFiles.safeFolderName(app.installDir.isEmpty ? app.name : app.installDir)
        return documents.appendingPathComponent("Downloads", isDirectory: true)
            .appendingPathComponent("\\(installName) [\\(appID)]", isDirectory: true)
    }

    func isInstalled(_ appID: UInt32) -> Bool {
        guard let root = gameRootURL(appID: appID) else { return false }
        let manifest = root.appendingPathComponent("steamapps/appmanifest_\\(appID).acf")
        let common = root.appendingPathComponent("steamapps/common", isDirectory: true)
        var isDirectory: ObjCBool = false
        let hasRoot = FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory) && isDirectory.boolValue
        let hasCommon = FileManager.default.fileExists(atPath: common.path, isDirectory: &isDirectory) && isDirectory.boolValue
        return hasRoot && hasCommon && FileManager.default.fileExists(atPath: manifest.path)
    }

    func deleteGameFiles(appID: UInt32) {
        guard activeDownloadAppID != appID, let root = gameRootURL(appID: appID) else { return }
        do {
            if FileManager.default.fileExists(atPath: root.path) {
                try FileManager.default.removeItem(at: root)
            }
            if lastDownloadAppID == appID {
                lastDownloadAppID = nil
                downloadProgress = nil
                downloadStatus = nil
                isDownloadCompleted = false
                isDownloadPaused = false
            }
            verificationMessage = "Game files removed."
        } catch {
            verificationMessage = "Could not remove game files: \\(error.localizedDescription)"
        }
    }

    func verifyGameFiles(appID: UInt32) {
        guard let root = gameRootURL(appID: appID) else {
            verificationMessage = "Game installation folder could not be located."
            return
        }
        let steamApps = root.appendingPathComponent("steamapps", isDirectory: true)
        let manifest = steamApps.appendingPathComponent("appmanifest_\\(appID).acf")
        let common = steamApps.appendingPathComponent("common", isDirectory: true)
        var isDirectory: ObjCBool = false
        let hasRoot = FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory) && isDirectory.boolValue
        let hasManifest = FileManager.default.fileExists(atPath: manifest.path)
        let hasCommon = FileManager.default.fileExists(atPath: common.path, isDirectory: &isDirectory) && isDirectory.boolValue
        if hasRoot && hasManifest && hasCommon {
            verificationMessage = "Basic check passed: game folder, Steam manifest, and common content folder are present. Full depot checksum verification is not yet implemented."
        } else {
            verificationMessage = "Installation is incomplete: " + [
                hasRoot ? nil : "game folder missing",
                hasManifest ? nil : "Steam app manifest missing",
                hasCommon ? nil : "common content folder missing"
            ].compactMap { $0 }.joined(separator: ", ") + "."
        }
    }

    func removeAllGameFiles() {
        guard activeDownloadAppID == nil,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let downloads = documents.appendingPathComponent("Downloads", isDirectory: true)
        do {
            if FileManager.default.fileExists(atPath: downloads.path) {
                try FileManager.default.removeItem(at: downloads)
            }
            lastDownloadAppID = nil
            downloadProgress = nil
            downloadStatus = nil
            isDownloadPaused = false
            isDownloadCompleted = false
            verificationMessage = "All downloaded game files removed."
        } catch {
            verificationMessage = "Could not remove game files: \\(error.localizedDescription)"
        }
    }

    func resetInMemoryState() {
        downloadTask?.cancel()
        downloadTask = nil
        session = nil
        fetcher = nil
        isLoading = false
        accountName = nil
        errorMessage = nil
        libraryApps = []
        supportedApps = [:]
        ownedDLC = []
        enabledDLCByGame = [:]
        downloadProgress = nil
        downloadStatus = nil
        activeDownloadAppID = nil
        lastDownloadAppID = nil
        isDownloadPaused = false
        isDownloadCompleted = false
        verificationMessage = nil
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
}
