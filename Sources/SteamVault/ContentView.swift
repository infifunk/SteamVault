import SwiftUI

private struct SupportedGame: Identifiable {
    let appID: UInt32
    let title: String
    let edition: String
    var id: UInt32 { appID }

    static let all = [
        SupportedGame(appID: 377160, title: "Fallout 4", edition: "Game of the Year Edition"),
        SupportedGame(appID: 22300, title: "Fallout 3", edition: "Game of the Year Edition")
    ]
}

struct ContentView: View {
    @StateObject private var library = SteamLibraryViewModel()
    @State private var showingSignIn = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.025, green: 0.04, blue: 0.06).ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                        accountCard
                        supportedGames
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
                Text("STEAM GAME CONTENT DOWNLOADER  •  v0.0.1")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1.5)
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
                Text("SteamVault checks your account's real licenses and DLC. Credentials stay on your device and are sent directly to Steam.")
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

    private var supportedGames: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SUPPORTED GAMES")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.4).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(library.accountName == nil ? "AWAITING STEAM" : "LIVE OWNERSHIP")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.cyan.opacity(0.8))
            }
            ForEach(SupportedGame.all) { game in gameCard(game) }
        }
    }

    private func gameCard(_ game: SupportedGame) -> some View {
        let app = library.supportedApps[game.appID]
        let dlc = library.dlc(for: game.appID)
        let owned = app != nil
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(colors: [.cyan.opacity(0.20), .black.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 56, height: 64)
                    Image(systemName: "gamecontroller.fill").font(.system(size: 23)).foregroundStyle(.cyan)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(game.title).font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    Text(game.edition).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                    Text("APP ID  \(game.appID)")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.cyan.opacity(0.8))
                }
                Spacer()
                Text(library.accountName == nil ? "—" : (owned ? "OWNED" : "NOT OWNED"))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(owned ? .green : .orange)
            }

            if owned && game.appID == 377160 {
                Divider().overlay(.white.opacity(0.08))
                HStack {
                    Text("OWNED DLC").font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.65))
                    Spacer()
                    Text("\(dlc.count) / \(library.totalDLC(for: game.appID))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(.cyan)
                }
                ForEach(dlc, id: \.appID) { item in
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        Text(item.name.isEmpty ? "DLC \(item.appID)" : item.name)
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.8))
                        Spacer()
                        Text("LICENSED").font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(.green.opacity(0.8))
                    }
                }
                if dlc.isEmpty {
                    Text("No Fallout 4 DLC licenses were returned by Steam.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.45))
                }
            }

            if owned {
                if library.activeDownloadAppID == game.appID {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressView(value: library.downloadProgress?.fraction ?? 0)
                            .tint(.cyan)
                        HStack {
                            Text(downloadCaption)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.7))
                            Spacer()
                            Button("Cancel") { library.cancelDownload() }
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.orange)
                        }
                    }
                } else {
                    Button {
                        library.startDownload(appID: game.appID)
                    } label: {
                        Label("DOWNLOAD GAME FILES", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(.cyan.opacity(0.15), in: RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(.plain)
                    .disabled(library.activeDownloadAppID != nil)
                }
                if let status = library.downloadStatus {
                    Text(status).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Label("Steam ownership verified", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.green.opacity(0.9))
            }
        }
        .padding(13)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15))
    }

    private var downloadCaption: String {
        guard let progress = library.downloadProgress else { return "Preparing manifests…" }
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
            Text("AUTHENTICATE  •  VERIFY  •  DOWNLOAD")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1.2).foregroundStyle(.cyan.opacity(0.7))
            Text("No JIT. No emulator. No game execution.")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.35))
            Text("SteamVault is not affiliated with Valve.")
                .font(.system(size: 9)).foregroundStyle(.white.opacity(0.25))
        }
        .frame(maxWidth: .infinity).padding(.top, 4)
    }
}

#Preview { ContentView() }
