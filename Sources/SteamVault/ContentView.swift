import SwiftUI

struct ContentView: View {
    @StateObject private var library = SteamLibraryViewModel()
    @State private var showingSignIn = false
    @State private var searchText = ""
    @State private var expandedApps: Set<UInt32> = []

    private var filteredApps: [SteamAppInfo] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return library.libraryApps }
        return library.libraryApps.filter {
            $0.name.localizedCaseInsensitiveContains(query) || String($0.appID).contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.025, green: 0.04, blue: 0.06).ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                        accountCard
                        librarySection
                        storageCard
                        footer
                    }
                    .padding(20)
                }
                .refreshable { await library.refresh() }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingSignIn) {
                SteamSignInSheet().preferredColorScheme(.dark)
            }
            .task { await library.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: SteamSignIn.didChange)) { _ in
                Task { await library.refresh() }
            }
        }
        .tint(.cyan)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("STEAMVAULT")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.white)
                Text("UNIVERSAL STEAM CONTENT INSTALLER  •  v0.0.1")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(.cyan)
            }
            Spacer()
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 25))
                .foregroundStyle(.cyan)
                .padding(13)
                .background(.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        }
        .padding(.top, 12)
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("STEAM ACCOUNT", systemImage: "person.crop.circle")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Circle().fill(library.accountName == nil ? Color.orange : Color.green).frame(width: 7, height: 7)
                Text(library.accountName == nil ? "DISCONNECTED" : "CONNECTED")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(library.accountName == nil ? .orange : .green)
            }
            if let name = library.accountName ?? SteamSignIn.accountName {
                Text(name).font(.system(size: 19, weight: .bold)).foregroundStyle(.white)
                HStack {
                    Button { Task { await library.refresh() } } label: {
                        Label("Refresh library", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered).tint(.cyan)
                    Spacer()
                    Button("Sign out") { SteamSignIn.signOut() }
                        .font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                }
            } else {
                Text("Connect your Steam library")
                    .font(.system(size: 19, weight: .bold)).foregroundStyle(.white)
                Text("Sign in to load your owned Steam games and licensed DLC. Credentials stay on your device and are sent directly to Steam.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.58))
                Button { showingSignIn = true } label: {
                    Label("CONNECT STEAM ACCOUNT", systemImage: "lock.open.fill")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(.cyan.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            if library.isLoading {
                ProgressView("Contacting Steam…").tint(.cyan).foregroundStyle(.white.opacity(0.7))
            }
            if let error = library.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(17)
        .background(Color(red: 0.07, green: 0.10, blue: 0.13), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.cyan.opacity(0.18), lineWidth: 1))
    }

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("YOUR STEAM LIBRARY")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.4).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text("\(library.libraryApps.count) GAMES")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.cyan.opacity(0.85))
            }
            if !library.libraryApps.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.45))
                    TextField("Search games or App IDs", text: $searchText)
                        .font(.system(size: 13))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(.white)
                }
                .padding(11)
                .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 11))
            }
            if library.accountName == nil {
                Text("Sign in to view your Steam library.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.45))
            } else if library.isLoading && library.libraryApps.isEmpty {
                ProgressView("Loading owned games…").tint(.cyan).foregroundStyle(.white.opacity(0.65))
            } else if filteredApps.isEmpty {
                Text(searchText.isEmpty ? "No playable apps were returned by Steam." : "No matching games.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.45))
            } else {
                ForEach(filteredApps, id: \.appID) { app in
                    gameCard(app)
                }
            }
        }
    }

    private func gameCard(_ app: SteamAppInfo) -> some View {
        let dlc = library.dlc(for: app.appID)
        let expanded = expandedApps.contains(app.appID)
        let installable = app.installableOnWindows
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(colors: [.cyan.opacity(0.20), .black.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 52, height: 58)
                    Image(systemName: app.type == .demo ? "play.rectangle.fill" : "gamecontroller.fill")
                        .font(.system(size: 21)).foregroundStyle(.cyan)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.name.isEmpty ? "Steam App \(app.appID)" : app.name)
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .lineLimit(2)
                    Text("\(app.type.rawValue.isEmpty ? "Steam app" : app.type.rawValue)  •  APP ID \(app.appID)")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.cyan.opacity(0.8))
                }
                Spacer(minLength: 4)
                Text(installable ? "READY" : "NO WINDOWS DEPOT")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(installable ? .green : .orange)
            }

            HStack(spacing: 8) {
                Button {
                    if expanded { expandedApps.remove(app.appID) } else { expandedApps.insert(app.appID) }
                } label: {
                    Label(expanded ? "Hide DLC" : "DLC OPTIONS", systemImage: "shippingbox")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                }
                .buttonStyle(.bordered).tint(.cyan)
                Text("\(dlc.filter { library.isDLCEnabled($0.appID, for: app.appID) }.count)/\(dlc.count) owned DLC selected")
                    .font(.system(size: 9, design: .monospaced)).foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 0)
            }

            if expanded {
                if dlc.isEmpty {
                    Text("Steam did not return any owned DLC for this app.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.45))
                } else {
                    VStack(spacing: 9) {
                        ForEach(dlc, id: \.appID) { item in
                            let hasGameDepot = app.depots.contains { $0.dlcAppID == item.appID }
                            let hasDLCAppDepots = !item.depots.isEmpty
                            let canDownload = hasGameDepot || hasDLCAppDepots
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name.isEmpty ? "DLC App \(item.appID)" : item.name)
                                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.white)
                                    Text(hasGameDepot ? "GAME DLC DEPOT" : (hasDLCAppDepots ? "SEPARATE DLC APP PACKAGE" : "UNLOCK-ONLY DLC"))
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundStyle(canDownload ? .cyan.opacity(0.8) : .white.opacity(0.4))
                                }
                                Spacer()
                                if canDownload {
                                    Toggle("Include DLC", isOn: Binding(
                                        get: { library.isDLCEnabled(item.appID, for: app.appID) },
                                        set: { library.setDLCEnabled($0, dlcID: item.appID, for: app.appID) }
                                    ))
                                    .labelsHidden()
                                    .tint(.cyan)
                                } else {
                                    Text("NO FILES")
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.35))
                                }
                            }
                        }
                    }
                    .padding(11)
                    .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                }
            }

            if library.activeDownloadAppID == app.appID {
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: library.downloadProgress?.fraction ?? 0).tint(.cyan)
                    HStack {
                        Text(downloadCaption)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer()
                        Button("Cancel") { library.cancelDownload() }
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange)
                    }
                }
            } else {
                Button { library.startDownload(appID: app.appID) } label: {
                    Label("DOWNLOAD GAME + SELECTED DLC", systemImage: "arrow.down.circle.fill")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(.cyan.opacity(0.15), in: RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.plain)
                .disabled(!installable || library.activeDownloadAppID != nil)
            }
            if let status = library.downloadStatus, library.activeDownloadAppID == nil || library.activeDownloadAppID == app.appID {
                Text(status).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(13)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15))
    }

    private var downloadCaption: String {
        guard let progress = library.downloadProgress else { return "Preparing Steam manifests…" }
        let done = ByteCountFormatter.string(fromByteCount: Int64(clamping: progress.doneBytes), countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: Int64(clamping: progress.totalBytes), countStyle: .file)
        return "\(progress.phase.rawValue.uppercased())  \(done) / \(total)"
    }

    private var storageCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "internaldrive.fill").font(.system(size: 21))
                .foregroundStyle(Color(red: 0.94, green: 0.72, blue: 0.35))
            VStack(alignment: .leading, spacing: 3) {
                Text("LOCAL STORAGE").font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
                Text("Files are saved in On My iPhone › SteamVault › Downloads")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.white)
            }
        }
        .padding(16)
        .background(Color(red: 0.07, green: 0.10, blue: 0.13), in: RoundedRectangle(cornerRadius: 16))
    }

    private var footer: some View {
        VStack(spacing: 5) {
            Text("AUTHENTICATE  •  SELECT  •  DOWNLOAD  •  VERIFY")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1.1).foregroundStyle(.cyan.opacity(0.7))
            Text("Steam-authorized content only. No JIT or game execution.")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.35))
            Text("SteamVault is not affiliated with Valve.")
                .font(.system(size: 9)).foregroundStyle(.white.opacity(0.25))
        }
        .frame(maxWidth: .infinity).padding(.top, 4)
    }
}

#Preview { ContentView() }
