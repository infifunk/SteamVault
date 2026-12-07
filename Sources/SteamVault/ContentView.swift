import SwiftUI

private enum SteamVaultTab: Hashable {
    case library, downloads, settings
}

private enum VaultAppearance: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: String { rawValue }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct ContentView: View {
    @StateObject private var library = SteamLibraryViewModel()
    @AppStorage("steamvault.appearance") private var appearance = VaultAppearance.system.rawValue
    @State private var selectedTab: SteamVaultTab = .library
    @State private var showingAccount = false
    @State private var searchText = ""

    private var preferredScheme: ColorScheme? {
        VaultAppearance(rawValue: appearance)?.colorScheme
    }

    private var filteredApps: [SteamAppInfo] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return library.libraryApps }
        return library.libraryApps.filter {
            $0.name.localizedCaseInsensitiveContains(query) || String($0.appID).contains(query)
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                libraryPage
                    .navigationTitle("Library")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { showingAccount = true } label: {
                                Image(systemName: library.accountName == nil ? "person.crop.circle" : "person.crop.circle.fill")
                                    .font(.title2)
                                    .symbolRenderingMode(.hierarchical)
                            }
                            .accessibilityLabel("Steam account")
                        }
                    }
                    .searchable(text: $searchText, prompt: "Search your games")
            }
            .tabItem { Label("Library", systemImage: "square.grid.2x2.fill") }
            .tag(SteamVaultTab.library)

            NavigationStack { downloadsPage.navigationTitle("Downloads") }
                .tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
                .tag(SteamVaultTab.downloads)

            NavigationStack { settingsPage.navigationTitle("Settings") }
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(SteamVaultTab.settings)
        }
        .tint(Color.accentColor)
        .preferredColorScheme(preferredScheme)
        .sheet(isPresented: $showingAccount) {
            NavigationStack {
                AccountPage(library: library)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .preferredColorScheme(preferredScheme)
        }
        .task { await library.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: SteamSignIn.didChange)) { _ in
            Task { await library.refresh() }
        }
    }

    private var libraryPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if let featured = library.libraryApps.first {
                    FeaturedGameCard(app: featured, library: library)
                } else {
                    welcomeCard
                }

                HStack(alignment: .firstTextBaseline) {
                    Text("My Library").font(.title2.bold())
                    Spacer()
                    Text("\(library.libraryApps.count) games")
                        .font(.subheadline).foregroundStyle(.secondary)
                }

                if library.isLoading && library.libraryApps.isEmpty {
                    ProgressView("Loading your Steam library…")
                        .frame(maxWidth: .infinity).padding(.vertical, 36)
                } else if let error = library.errorMessage, library.libraryApps.isEmpty {
                    ContentUnavailableView("Couldn't load your library", systemImage: "wifi.exclamationmark", description: Text(error))
                } else if filteredApps.isEmpty {
                    ContentUnavailableView(searchText.isEmpty ? "Your library is empty" : "No games found",
                                            systemImage: "gamecontroller",
                                            description: Text(searchText.isEmpty ? "Connect your Steam account to see your games." : "Try another title or App ID."))
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
                        ForEach(filteredApps, id: \.appID) { app in
                            NavigationLink {
                                GameDetailPage(app: app, library: library)
                            } label: {
                                GameLibraryTile(app: app)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let error = library.errorMessage, !library.libraryApps.isEmpty {
                    Text(error).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .refreshable { await library.refresh() }
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "steam").font(.system(size: 38))
                .foregroundStyle(.primary)
            Text("Your games, together.")
                .font(.largeTitle.bold())
            Text("Connect Steam to bring your owned games and downloadable content into SteamVault.")
                .font(.body).foregroundStyle(.secondary)
            Button { showingAccount = true } label: {
                Label("Connect Steam", systemImage: "person.crop.circle.badge.plus")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 13)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.35)))
    }

    private var downloadsPage: some View {
        List {
            Section {
                if let activeID = library.activeDownloadAppID,
                   let app = library.libraryApps.first(where: { $0.appID == activeID }) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            SteamArtwork(appID: app.appID, style: .capsule)
                                .frame(width: 92, height: 54)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(app.name).font(.headline)
                                Text("Downloading game content")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if let progress = library.downloadProgress {
                            ProgressView(value: progress.fraction)
                            Text("\(progress.phase.rawValue) · \(ByteCountFormatter.string(fromByteCount: Int64(clamping: progress.doneBytes), countStyle: .file)) of \(ByteCountFormatter.string(fromByteCount: Int64(clamping: progress.totalBytes), countStyle: .file))")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            ProgressView()
                        }
                        Button("Cancel download", role: .destructive) { library.cancelDownload() }
                    }
                    .padding(.vertical, 6)
                } else {
                    ContentUnavailableView("Nothing downloading", systemImage: "arrow.down.circle", description: Text("Downloads you start from a game page will appear here."))
                }
            } header: { Text("In Progress") }

            if let status = library.downloadStatus {
                Section("Latest Activity") {
                    Text(status).font(.subheadline)
                }
            }

            Section {
                Label("Downloaded files are saved in On My iPhone › SteamVault › Downloads.", systemImage: "folder")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private var settingsPage: some View {
        List {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    ForEach(VaultAppearance.allCases) { item in
                        Text(item.rawValue).tag(item.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Text("Choose Light, Dark, or follow your iPhone's system appearance.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section("Account") {
                Button { showingAccount = true } label: {
                    HStack {
                        Label("Steam Account", systemImage: "person.crop.circle")
                        Spacer()
                        Text(library.accountName ?? "Not connected")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .foregroundStyle(.primary)
            }

            Section("Storage") {
                Label("SteamVault Downloads", systemImage: "internaldrive")
                Text("Game files are stored locally in the app's Documents folder and are accessible in the Files app.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section("Credits") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("SteamVault").font(.headline)
                    Text("Created by infifunk").font(.subheadline).foregroundStyle(.secondary)
                }
                Link(destination: URL(string: "https://github.com/infifunk")!) {
                    Label("github.com/infifunk", systemImage: "link")
                }
                Link(destination: URL(string: "https://github.com/infifunk/SteamVault")!) {
                    Label("SteamVault Repository", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            }

            Section {
                HStack {
                    Text("Version")
                    Spacer()
                    Text("0.0.1").foregroundStyle(.secondary)
                }
                Text("SteamVault is independent and is not affiliated with Valve.")
                    .font(.footnote).foregroundStyle(.secondary)
            } footer: {
                Text("SteamVault · Your Steam Library on iOS")
                    .frame(maxWidth: .infinity).padding(.top, 8)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

private struct AccountPage: View {
    @ObservedObject var library: SteamLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showingSignIn = false

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "steam").font(.system(size: 36))
                        .frame(width: 62, height: 62)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(library.accountName ?? SteamSignIn.accountName ?? "Not connected")
                            .font(.headline)
                        Text(library.accountName == nil ? "Connect to sync your owned library" : "Steam account connected")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
            }

            Section("Steam") {
                if library.accountName == nil && SteamSignIn.accountName == nil {
                    Button { showingSignIn = true } label: {
                        Label("Sign in to Steam", systemImage: "person.crop.circle.badge.checkmark")
                    }
                } else {
                    Button { Task { await library.refresh() } } label: {
                        Label("Refresh library", systemImage: "arrow.clockwise")
                    }
                    Button("Sign out", role: .destructive) {
                        SteamSignIn.signOut()
                        Task { await library.refresh() }
                    }
                }
                if library.isLoading { ProgressView("Connecting to Steam…") }
                if let error = library.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }

            Section {
                Text("Steam authentication is handled directly by Steam. Your credentials are not stored by SteamVault.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
        .sheet(isPresented: $showingSignIn) {
            SteamSignInSheet()
        }
    }
}

private struct FeaturedGameCard: View {
    let app: SteamAppInfo
    let library: SteamLibraryViewModel
    var body: some View {
        NavigationLink {
            // Navigation is supplied by the parent library stack.
            GameDetailPage(app: app, library: library)
        } label: {
            ZStack(alignment: .bottomLeading) {
                SteamArtwork(appID: app.appID, style: .hero)
                    .frame(height: 220)
                LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 6) {
                    Text("FEATURED").font(.caption2.weight(.bold)).tracking(1.2)
                    Text(app.name).font(.title.bold()).lineLimit(2)
                    Text("In your Steam library")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                }
                .foregroundStyle(.white).padding(18)
            }
            .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 25).strokeBorder(.white.opacity(0.25)))
            .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
        }
        .buttonStyle(.plain)
    }
}

private struct GameLibraryTile: View {
    let app: SteamAppInfo
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SteamArtwork(appID: app.appID, style: .portrait)
                .aspectRatio(0.72, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.title3).symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.45))
                        .padding(8)
                }
            Text(app.name.isEmpty ? "Steam App \(app.appID)" : app.name)
                .font(.subheadline.weight(.semibold)).lineLimit(2)
                .foregroundStyle(.primary)
            Text(app.installableOnWindows ? "Ready to download" : "No Windows depot")
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GameDetailPage: View {
    let app: SteamAppInfo
    let library: SteamLibraryViewModel
    @State private var selectedSection = "Overview"

    private var dlcItems: [SteamAppInfo] { library.dlc(for: app.appID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SteamArtwork(appID: app.appID, style: .hero)
                    .frame(height: 245)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: 22))
                        Text(app.name).font(.largeTitle.bold()).foregroundStyle(.white)
                            .padding(18)
                    }

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(app.name).font(.title2.bold())
                        Text("Steam App ID · \(app.appID)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label("Owned", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.green)
                }

                Button {
                    library.startDownload(appID: app.appID)
                } label: {
                    Label("Download Game", systemImage: "arrow.down.circle.fill")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!(app.installableOnWindows) || library.activeDownloadAppID != nil)

                Picker("Section", selection: $selectedSection) {
                    Text("Overview").tag("Overview")
                    Text("DLC").tag("DLC")
                    Text("Details").tag("Details")
                }
                .pickerStyle(.segmented)

                if selectedSection == "DLC" {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Downloadable Content").font(.title3.bold())
                        Text("Choose which owned DLC to include with this download.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if dlcItems.isEmpty {
                            ContentUnavailableView("No owned DLC found", systemImage: "shippingbox")
                        } else {
                            ForEach(dlcItems, id: \.appID) { item in
                                let hasParentDepot = app.depots.contains { $0.dlcAppID == item.appID }
                                let hasSeparateDepots = !item.depots.isEmpty
                                HStack(spacing: 12) {
                                    SteamArtwork(appID: item.appID, style: .capsule)
                                        .frame(width: 82, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.name.isEmpty ? "DLC \(item.appID)" : item.name)
                                            .font(.subheadline.weight(.medium))
                                        Text(hasParentDepot ? "Included game depot" : (hasSeparateDepots ? "Separate DLC package" : "Unlock-only content"))
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if hasParentDepot || hasSeparateDepots {
                                        Toggle(item.name, isOn: Binding(
                                            get: { library.isDLCEnabled(item.appID, for: app.appID) },
                                            set: { library.setDLCEnabled($0, dlcID: item.appID, for: app.appID) }
                                        ))
                                        .labelsHidden()
                                    } else {
                                        Image(systemName: "info.circle").foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(10)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                            }
                        }
                    }
                } else if selectedSection == "Details" {
                    VStack(alignment: .leading, spacing: 10) {
                        detailRow("Developer platform", value: "Windows")
                        detailRow("App ID", value: String(app.appID))
                        detailRow("Install folder", value: app.installDir.isEmpty ? "Not provided by Steam" : app.installDir)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("About").font(.title3.bold())
                        Text("SteamVault downloads Windows game content that your Steam account is licensed to access. Game files are saved locally on your iPhone.")
                            .font(.body).foregroundStyle(.secondary)
                    }
                }

                if let status = library.downloadStatus {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(18)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(app.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detailRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline).padding(.vertical, 5)
    }
}

private struct SteamArtwork: View {
    enum Style { case hero, portrait, capsule }
    let appID: UInt32
    let style: Style

    private var imageURL: URL? {
        let filename: String
        switch style {
        case .hero: filename = "library_hero.jpg"
        case .portrait: filename = "library_600x900.jpg"
        case .capsule: filename = "header.jpg"
        }
        return URL(string: "https://cdn.akamai.steamstatic.com/steam/apps/\(appID)/\(filename)")
    }

    private var fallbackURL: URL? {
        URL(string: "https://cdn.akamai.steamstatic.com/steam/apps/\(appID)/header.jpg")
    }

    var body: some View {
        AsyncImage(url: imageURL) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            case .failure:
                if style != .capsule {
                    AsyncImage(url: fallbackURL) { fallback in
                        switch fallback {
                        case .success(let image): image.resizable().scaledToFill()
                        case .empty: ZStack { placeholder; ProgressView().tint(.white.opacity(0.8)) }
                        case .failure: placeholder
                        @unknown default: placeholder
                        }
                    }
                } else { placeholder }
            case .empty:
                ZStack { placeholder; ProgressView().tint(.white.opacity(0.8)) }
            @unknown default:
                placeholder
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .accessibilityLabel("Steam artwork for app \(appID)")
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [Color.blue.opacity(0.65), Color.purple.opacity(0.55), Color.black.opacity(0.8)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.white.opacity(0.75))
        }
    }
}
