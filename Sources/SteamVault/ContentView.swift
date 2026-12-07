import SwiftUI

struct ContentView: View {
    @State private var games = Game.demoLibrary
    @State private var showingDemoNotice = false

    private let service: SteamLibraryService = DemoSteamLibraryService()

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.035, green: 0.055, blue: 0.075).ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        header
                        connectionCard
                        librarySection
                        storageCard
                        footer
                    }
                    .padding(20)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task {
                games = (try? await service.loadLibrary()) ?? Game.demoLibrary
            }
            .alert("Demo library", isPresented: $showingDemoNotice) {
                Button("Got it", role: .cancel) { }
            } message: {
                Text("Steam sign-in and real library retrieval are not implemented yet. These Fallout entries are sample data, not a confirmation of ownership.")
            }
        }
        .tint(Color.cyan)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("STEAMVAULT")
                    .font(.system(size: 27, weight: .black, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(.white)
                Text("GAME CONTENT DOWNLOADER")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.8)
                    .foregroundStyle(Color.cyan.opacity(0.8))
            }
            Spacer()
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(Color.cyan)
                .padding(13)
                .background(Color.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 15))
        }
        .padding(.top, 12)
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("STEAM ACCOUNT", systemImage: "person.crop.circle")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.75))
                Spacer()
                Text("NOT CONNECTED")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.orange)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.12), in: Capsule())
            }
            Text("Connect your library")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
            Text("Steam authentication is the next development milestone. Your credentials will be handled directly on-device.")
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.58))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showingDemoNotice = true
            } label: {
                Label("Connection coming in next build", systemImage: "lock.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color.cyan.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(Color.cyan)
            }
            .buttonStyle(.plain)
        }
        .padding(17)
        .background(Color(red: 0.075, green: 0.105, blue: 0.135), in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(Color.cyan.opacity(0.18), lineWidth: 1))
    }

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("LIBRARY PREVIEW")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Color.white.opacity(0.65))
                Spacer()
                Text("DEMO DATA")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.orange)
            }

            ForEach(games) { game in
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(LinearGradient(colors: [Color(red: 0.13, green: 0.25, blue: 0.29), Color(red: 0.10, green: 0.13, blue: 0.17)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 58, height: 68)
                        Image(systemName: "gamecontroller.fill")
                            .font(.system(size: 23))
                            .foregroundStyle(Color.cyan.opacity(0.9))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(game.title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                        Text(game.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.55))
                        Text("APP ID  \\(game.appID)  •  \\(game.system.uppercased())")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.cyan.opacity(0.75))
                    }
                    Spacer()
                    Image(systemName: "lock.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.35))
                }
                .padding(12)
                .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 15))
            }
        }
    }

    private var storageCard: some View {
        HStack(spacing: 13) {
            Image(systemName: "internaldrive.fill")
                .font(.system(size: 22))
                .foregroundStyle(Color(red: 0.94, green: 0.72, blue: 0.35))
            VStack(alignment: .leading, spacing: 3) {
                Text("LOCAL STORAGE")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.65))
                Text("No game files downloaded")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
            }
            Spacer()
            Text("0 GB")
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(16)
        .background(Color(red: 0.075, green: 0.105, blue: 0.135), in: RoundedRectangle(cornerRadius: 16))
    }

    private var footer: some View {
        VStack(spacing: 5) {
            Text("DOWNLOAD  •  ORGANIZE  •  EXPORT")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1.5)
                .foregroundStyle(Color.cyan.opacity(0.75))
            Text("SteamVault is not affiliated with Valve.")
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.35))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }
}

#Preview {
    ContentView()
}
