import SwiftUI

private enum VaultTab: Hashable { case library, downloads, settings }
private enum VaultTheme: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: String { rawValue }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct ContentView: View {
    @StateObject private var library = SteamLibraryViewModel()
    @AppStorage("steamvault.appearance") private var theme = VaultTheme.system.rawValue
    @State private var tab: VaultTab = .library
    @State private var search = ""

    private var scheme: ColorScheme? { VaultTheme(rawValue: theme)?.scheme }
    private var apps: [SteamAppInfo] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return library.libraryApps }
        return library.libraryApps.filter { $0.name.localizedCaseInsensitiveContains(q) || String($0.appID).contains(q) }
    }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                libraryScreen
                    .navigationTitle("Discover")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink { AccountScreen(library: library) } label: {
                                Image(systemName: "person.crop.circle.fill").font(.title2)
                            }
                            .accessibilityLabel("Steam account")
                        }
                    }
            }
            .tabItem { Label("Library", systemImage: "square.grid.2x2.fill") }
            .tag(VaultTab.library)

            NavigationStack { DownloadsScreen(library: library).navigationTitle("Downloads") }
                .tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
                .tag(VaultTab.downloads)

            NavigationStack { SettingsScreen(library: library, theme: $theme).navigationTitle("Settings") }
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(VaultTab.settings)
        }
        .tint(.blue)
        .preferredColorScheme(scheme)
        .task { await library.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: SteamSignIn.didChange)) { _ in
            Task { await library.refresh() }
        }
    }

    private var libraryScreen: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 26) {
                if let featured = library.libraryApps.first {
                    FeaturedShelf(app: featured, library: library)
                } else {
                    WelcomeShelf(isConnected: library.accountName != nil)
                }

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Your Games").font(.title2.bold())
                        Spacer()
                        Text("\(library.libraryApps.count) titles").font(.subheadline).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Search games or App IDs", text: $search)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    .padding(.horizontal, 15).padding(.vertical, 12)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16))
                    if library.isLoading && library.libraryApps.isEmpty {
                        ProgressView("Loading your Steam library…").frame(maxWidth: .infinity).padding(32)
                    } else if let error = library.errorMessage, library.libraryApps.isEmpty {
                        ContentUnavailableView("Unable to load library", systemImage: "wifi.exclamationmark", description: Text(error))
                    } else if apps.isEmpty {
                        ContentUnavailableView(search.isEmpty ? "No games yet" : "No results", systemImage: "gamecontroller", description: Text(search.isEmpty ? "Connect your Steam account to see your games." : "Try a different title or App ID."))
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 20) {
                            ForEach(apps, id: \.appID) { app in
                                NavigationLink { GameScreen(app: app, library: library) } label: {
                                    GameTile(app: app)
                                }
                                .buttonStyle(.plain)
                            }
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
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
        .refreshable { await library.refresh() }
    }
}

private struct WelcomeShelf: View {
    let isConnected: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "gamecontroller.fill").font(.system(size: 34)).foregroundStyle(.blue)
            Text("Your library, beautifully organized.")
                .font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true)
            Text(isConnected ? "Your Steam library is ready to refresh." : "Connect your Steam account to see your games, artwork, and downloadable content.")
                .foregroundStyle(.secondary)
            NavigationLink { AccountScreen(library: nil) } label: {
                Label("Connect Steam", systemImage: "person.crop.circle.badge.plus")
                    .font(.headline).padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .glassCard()
    }
}

private struct FeaturedShelf: View {
    let app: SteamAppInfo
    let library: SteamLibraryViewModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("FEATURED FROM YOUR LIBRARY").font(.caption.weight(.bold)).tracking(1.1).foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "sparkles").foregroundStyle(.blue)
            }
            NavigationLink { GameScreen(app: app, library: library) } label: {
                ZStack(alignment: .bottomLeading) {
                    SteamArtwork(appID: app.appID, kind: .hero).frame(height: 218)
                    LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .center, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(app.name).font(.title.bold()).lineLimit(2)
                        Text("Explore game details and available DLC")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                    }
                    .foregroundStyle(.white).padding(18)
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(.plain)
            .glassCard()
        }
    }
}

private struct GameTile: View {
    let app: SteamAppInfo
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SteamArtwork(appID: app.appID, kind: .portrait)
                .aspectRatio(0.72, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            Text(app.name.isEmpty ? "Steam App \(app.appID)" : app.name)
                .font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
            HStack(spacing: 5) {
                Circle().fill(app.installableOnWindows ? Color.green : Color.secondary).frame(width: 6, height: 6)
                Text(app.installableOnWindows ? "Available to download" : "No Windows depot")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GameScreen: View {
    let app: SteamAppInfo
    @ObservedObject var library: SteamLibraryViewModel
    @State private var section = "Overview"

    private var dlc: [SteamAppInfo] { library.dlc(for: app.appID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SteamArtwork(appID: app.appID, kind: .hero)
                    .frame(height: 235).clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: 23))
                        Text(app.name).font(.largeTitle.bold()).foregroundStyle(.white).padding(18)
                    }
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(app.name).font(.title2.bold())
                        Text("Steam App ID · \(app.appID)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label("Owned", systemImage: "checkmark.seal.fill").font(.caption.weight(.semibold)).foregroundStyle(.green)
                }
                Button { library.startDownload(appID: app.appID) } label: {
                    Label("Download Game", systemImage: "arrow.down.circle.fill")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 13)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!app.installableOnWindows || library.activeDownloadAppID != nil)
                Picker("Details", selection: $section) {
                    Text("Overview").tag("Overview")
                    Text("DLC").tag("DLC")
                    Text("Details").tag("Details")
                }
                .pickerStyle(.segmented)
                if section == "DLC" {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Your Downloadable Content").font(.title3.bold())
                        if dlc.isEmpty {
                            ContentUnavailableView("No owned DLC found", systemImage: "shippingbox")
                        } else {
                            ForEach(dlc, id: \.appID) { item in
                                let parentDepot = app.depots.contains { $0.dlcAppID == item.appID }
                                let separate = !item.depots.isEmpty
                                HStack(spacing: 12) {
                                    SteamArtwork(appID: item.appID, kind: .capsule).frame(width: 86, height: 49)
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.name.isEmpty ? "DLC \(item.appID)" : item.name).font(.subheadline.weight(.medium))
                                        Text(parentDepot ? "Included with game" : (separate ? "Separate DLC package" : "Unlock-only content"))
                                            .font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if parentDepot || separate {
                                        Toggle("Include", isOn: Binding(
                                            get: { library.isDLCEnabled(item.appID, for: app.appID) },
                                            set: { library.setDLCEnabled($0, dlcID: item.appID, for: app.appID) }
                                        )).labelsHidden()
                                    } else {
                                        Text("NO FILES").font(.caption2).foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(10).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)).glassCard()
                            }
                        }
                    }
                } else if section == "Details" {
                    LabeledContent("Platform", value: "Windows")
                    LabeledContent("App ID", value: String(app.appID))
                    LabeledContent("Install folder", value: app.installDir.isEmpty ? "Not provided" : app.installDir)
                } else {
                    Text("About").font(.title3.bold())
                    Text("SteamVault downloads Windows game content that your Steam account is licensed to access. Files are saved locally on your iPhone.")
                        .foregroundStyle(.secondary)
                }
                if library.activeDownloadAppID == app.appID {
                    ProgressView("Downloading…")
                }
                if let status = library.downloadStatus {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(18)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(app.name).navigationBarTitleDisplayMode(.inline)
    }
}

private struct DownloadsScreen: View {
    @ObservedObject var library: SteamLibraryViewModel
    var body: some View {
        List {
            Section("In Progress") {
                if let id = library.activeDownloadAppID,
                   let app = library.libraryApps.first(where: { $0.appID == id }) {
                    HStack(spacing: 12) {
                        SteamArtwork(appID: app.appID, kind: .capsule).frame(width: 90, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(app.name).font(.headline)
                            Text("Steam content download").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        ProgressView()
                    }
                    Button("Cancel download", role: .destructive) { library.cancelDownload() }
                } else {
                    ContentUnavailableView("Nothing downloading", systemImage: "arrow.down.circle", description: Text("Downloads you start from a game page appear here."))
                }
            }
            if let status = library.downloadStatus {
                Section("Latest Activity") { Text(status).font(.subheadline) }
            }
            Section {
                Label("Files are saved in On My iPhone › SteamVault › Downloads.", systemImage: "folder")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct AccountScreen: View {
    @ObservedObject var library: SteamLibraryViewModel
    @State private var showingSignIn = false

    init(library: SteamLibraryViewModel?) {
        _library = ObservedObject(wrappedValue: library ?? SteamLibraryViewModel())
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "steam").font(.system(size: 34))
                        .frame(width: 58, height: 58)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 17))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(library.accountName ?? SteamSignIn.accountName ?? "Not connected").font(.headline)
                        Text(library.accountName == nil ? "Connect your Steam account" : "Steam account connected")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 7)
            }
            Section("Steam") {
                if library.accountName == nil && SteamSignIn.accountName == nil {
                    Button { showingSignIn = true } label: { Label("Sign in to Steam", systemImage: "person.crop.circle.badge.checkmark") }
                } else {
                    Button { Task { await library.refresh() } } label: { Label("Refresh library", systemImage: "arrow.clockwise") }
                    Button("Sign out", role: .destructive) { SteamSignIn.signOut(); Task { await library.refresh() } }
                }
                if library.isLoading { ProgressView("Connecting to Steam…") }
                if let error = library.errorMessage { Text(error).font(.footnote).foregroundStyle(.red) }
            }
            Section {
                Text("Steam authentication is handled directly by Steam. Credentials are not stored by SteamVault.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Steam Account").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingSignIn) { SteamSignInSheet() }
    }
}

private struct SettingsScreen: View {
    @ObservedObject var library: SteamLibraryViewModel
    @Binding var theme: String
    var body: some View {
        List {
            Section("Appearance") {
                Picker("Theme", selection: $theme) {
                    ForEach(VaultTheme.allCases) { option in Text(option.rawValue).tag(option.rawValue) }
                }.pickerStyle(.segmented)
                Text("Choose Light, Dark, or follow your iPhone's appearance.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Account") {
                NavigationLink { AccountScreen(library: library) } label: {
                    LabeledContent("Steam Account", value: library.accountName ?? "Not connected")
                }
            }
            Section("Storage") {
                Label("SteamVault Downloads", systemImage: "internaldrive")
                Text("Game files are stored in the app's Documents folder and are visible in Files.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Credits") {
                LabeledContent("SteamVault", value: "Created by infifunk")
                Link(destination: URL(string: "https://github.com/infifunk")!) {
                    Label("github.com/infifunk", systemImage: "link")
                }
                Link(destination: URL(string: "https://github.com/infifunk/SteamVault")!) {
                    Label("SteamVault Repository", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            }
            Section {
                LabeledContent("Version", value: "0.0.1")
                Text("SteamVault is independent and is not affiliated with Valve.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct SteamArtwork: View {
    enum Kind { case hero, portrait, capsule }
    let appID: UInt32
    let kind: Kind

    private var url: URL? {
        let file: String
        switch kind {
        case .hero: file = "library_hero.jpg"
        case .portrait: file = "library_600x900.jpg"
        case .capsule: file = "header.jpg"
        }
        return URL(string: "https://cdn.akamai.steamstatic.com/steam/apps/\(appID)/\(file)")
    }
    private var fallback: URL? { URL(string: "https://cdn.akamai.steamstatic.com/steam/apps/\(appID)/header.jpg") }

    var body: some View {
        GeometryReader { geometry in
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    if kind == .capsule {
                        placeholder
                    } else {
                        AsyncImage(url: fallback) { fallbackPhase in
                            switch fallbackPhase {
                            case .success(let image): image.resizable().scaledToFill()
                            case .empty: ZStack { placeholder; ProgressView() }
                            case .failure: placeholder
                            @unknown default: placeholder
                            }
                        }
                    }
                case .empty:
                    ZStack { placeholder; ProgressView() }
                @unknown default:
                    placeholder
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [.blue.opacity(0.65), .purple.opacity(0.5), .black.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "gamecontroller.fill").font(.system(size: 32)).foregroundStyle(.white.opacity(0.8))
        }
    }
}

private struct GlassCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        } else {
            content.overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.2), lineWidth: 1))
        }
    }
}
private extension View { func glassCard() -> some View { modifier(GlassCardModifier()) } }

#Preview { ContentView() }
