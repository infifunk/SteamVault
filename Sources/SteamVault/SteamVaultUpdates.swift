import SwiftUI
import CryptoKit
import UIKit

private let steamVaultSourceURL = URL(string: "https://raw.githubusercontent.com/infifunk/SteamVault/main/app-repo.json")!

private struct SteamVaultSource: Decodable {
    let apps: [SourceApp]
    struct SourceApp: Decodable {
        let bundleIdentifier: String
        let versions: [SteamVaultSourceVersion]
    }
}

struct SteamVaultSourceVersion: Codable, Identifiable {
    var id: String { "\(version)-\(buildVersion)" }
    let version: String
    let buildVersion: String
    let date: String
    let localizedDescription: String
    let downloadURL: URL
    let size: Int
    let minOSVersion: String?
    let sha256: String?
}

@MainActor
private final class SteamVaultUpdateModel: ObservableObject {
    @Published var latest: SteamVaultSourceVersion?
    @Published var isChecking = false
    @Published var checkedAt: Date?
    @Published var status: String?
    @Published var error: String?
    @Published var downloadedIPA: URL?
    @Published var isDownloading = false
    @Published var handoffMessage: String?

    var sideStoreAvailable: Bool {
        UIApplication.shared.canOpenURL(URL(string: "sidestore://")!)
    }

    var liveContainerAvailable: Bool {
        UIApplication.shared.canOpenURL(URL(string: "livecontainer://")!)
    }

    private let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    private let currentBuild = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"

    init() {
        if let cached = UserDefaults.standard.string(forKey: "steamvault.update.cachedRelease"),
           let data = cached.data(using: .utf8),
           let release = try? JSONDecoder().decode(SteamVaultSourceVersion.self, from: data) {
            latest = release
            status = "Previously discovered update"
        }
    }

    var hasUpdate: Bool {
        guard let latest else { return false }
        return isNewer(latest.version, than: currentVersion) ||
            (latest.version == currentVersion && ((Int(latest.buildVersion) ?? 0) > (Int(currentBuild) ?? 0)))
    }

    func checkForUpdates() async {
        guard !isChecking else { return }
        isChecking = true
        error = nil
        status = nil
        defer { isChecking = false }
        do {
            var request = URLRequest(url: steamVaultSourceURL)
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("SteamVault iOS updater", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let source = try JSONDecoder().decode(SteamVaultSource.self, from: data)
            guard let app = source.apps.first(where: { $0.bundleIdentifier == "com.github.infifunk.steamvault" }),
                  let newest = app.versions.max(by: { isNewer($1.version, than: $0.version) }) else {
                throw UpdateError.invalidFeed
            }
            latest = newest
            checkedAt = Date()
            if let encoded = try? JSONEncoder().encode(newest),
               let string = String(data: encoded, encoding: .utf8) {
                UserDefaults.standard.set(string, forKey: "steamvault.update.cachedRelease")
            }
            status = hasUpdate ? "Update available" : "SteamVault is up to date"
            if !hasUpdate {
                UserDefaults.standard.removeObject(forKey: "steamvault.update.dismissedRelease")
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func downloadUpdate() async {
        guard let latest, !isDownloading else { return }
        isDownloading = true
        error = nil
        defer { isDownloading = false }
        do {
            let (temporaryURL, response) = try await URLSession.shared.download(from: latest.downloadURL)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            let data = try Data(contentsOf: temporaryURL)
            guard data.count == latest.size else { throw UpdateError.sizeMismatch }
            if let expected = latest.sha256?.lowercased() {
                let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                guard actual == expected else { throw UpdateError.checksumMismatch }
            }
            let destination = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("SteamVault-\(latest.version).ipa")
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temporaryURL, to: destination)
            downloadedIPA = destination
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func isNewer(_ candidate: String, than installed: String) -> Bool {
        let lhs = candidate.split(separator: ".").compactMap { Int($0) }
        let rhs = installed.split(separator: ".").compactMap { Int($0) }
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    enum UpdateError: LocalizedError {
        case invalidFeed, sizeMismatch, checksumMismatch
        var errorDescription: String? {
            switch self {
            case .invalidFeed: return "The SteamVault source did not contain a valid app release."
            case .sizeMismatch: return "The downloaded IPA size did not match the source listing."
            case .checksumMismatch: return "SHA-256 verification failed. The IPA was not kept."
            }
        }
    }
}

@MainActor
struct SteamVaultUpdatesScreen: View {
    @StateObject private var model = SteamVaultUpdateModel()

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("SteamVault Updates", systemImage: "arrow.down.app.fill")
                        .font(.title2.weight(.bold))
                    Text("The latest published SteamVault release is checked when you open this page. You can also refresh manually.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.padding(.vertical, 6)
                Button {
                    Task { await model.checkForUpdates() }
                } label: {
                    HStack {
                        Label("Check Again", systemImage: "arrow.clockwise")
                        Spacer()
                        if model.isChecking { ProgressView() }
                    }
                }
                .disabled(model.isChecking)
                if let status = model.status {
                    Label(status, systemImage: model.hasUpdate ? "arrow.up.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(model.hasUpdate ? Color.accentColor : Color.green)
                }
                if let checkedAt = model.checkedAt {
                    Text("Last checked: \(checkedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let error = model.error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(.red)
                }
            }
            if let release = model.latest {
                Section("Latest Release") {
                    LabeledContent("Version", value: release.version)
                    LabeledContent("Build", value: release.buildVersion)
                    LabeledContent("Published", value: release.date)
                    LabeledContent("IPA Size", value: ByteCountFormatter.string(fromByteCount: Int64(release.size), countStyle: .file))
                    if let minimum = release.minOSVersion {
                        LabeledContent("Minimum iOS", value: minimum)
                    }
                    Text(release.localizedDescription)
                        .font(.footnote).textSelection(.enabled)
                    if model.hasUpdate {
                        Button {
                            Task { await model.downloadUpdate() }
                        } label: {
                            HStack {
                                Label("Update", systemImage: "arrow.down.circle.fill")
                                Spacer()
                                if model.isDownloading { ProgressView() }
                            }
                        }
                        .disabled(model.isDownloading)
                    }
                }
            }
            if let release = model.latest, let ipa = model.downloadedIPA, model.hasUpdate {
                Section("Install Update") {
                    if model.sideStoreAvailable {
                        Button {
                            var components = URLComponents()
                            components.scheme = "sidestore"
                            components.host = "install"
                            components.queryItems = [URLQueryItem(name: "url", value: release.downloadURL.absoluteString)]
                            guard let handoff = components.url else { return }
                            UIApplication.shared.open(handoff) { opened in
                                model.handoffMessage = opened
                                    ? "SideStore was opened with the SteamVault update."
                                    : "SideStore could not be opened. Try another install method."
                            }
                        } label: {
                            Label("Install with SideStore", systemImage: "arrow.up.forward.app")
                        }
                    }
                    if model.liveContainerAvailable {
                        ShareLink(item: ipa) {
                            Label("Install with LiveContainer", systemImage: "square.and.arrow.up")
                        }
                    }
                    ShareLink(item: ipa) {
                        Label("Save / Share IPA", systemImage: "folder")
                    }
                    if let message = model.handoffMessage {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("The IPA is downloaded and verified before these options appear. LiveContainer opens its share extension; select its Install action. Save / Share IPA opens the iOS share sheet, where you can save it to Files.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SteamVaultBackdrop())
        .navigationTitle("Updates")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.checkForUpdates()
        }
    }
}
