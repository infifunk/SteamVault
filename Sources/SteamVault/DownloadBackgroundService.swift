import AVFoundation
import ActivityKit
import BackgroundTasks
import UIKit
import UserNotifications

/// Keeps a user-started Steam download running after SteamVault is backgrounded.
/// iOS 26+ uses Apple's continued-processing task. Older iOS versions use the
/// optional silent-audio compatibility path while a download is active.
@MainActor
final class DownloadBackgroundService {
    static let shared = DownloadBackgroundService()

    private let taskIdentifier = "com.github.infifunk.steamvault.download.queue"
    // Store as AnyObject so the iOS 26-only type is not exposed in an iOS 17 property declaration.
    private var continuedTask: AnyObject?
    private var registrationAttempted = false
    private var audioPlayer: AVAudioPlayer?
    private var expiration: (() -> Void)?
    private var downloadName = "Steam download"
    private var isActive = false
    private var notificationPermissionRequested = false
    private var liveActivity: Activity<SteamDownloadActivityAttributes>?
    private var latestActivityState = SteamDownloadActivityAttributes.ContentState(
        completedBytes: 0, totalBytes: 0, progress: 0, status: "Preparing"
    )

    private init() {}

    func start(name: String, appID: UInt32, onExpiration: @escaping () -> Void) {
        guard !isActive else { return }
        isActive = true
        downloadName = name
        expiration = onExpiration
        latestActivityState = SteamDownloadActivityAttributes.ContentState(
            completedBytes: 0, totalBytes: 0, progress: 0, status: "Preparing"
        )
        beginLiveActivity(appID: appID, gameName: name)
        requestNotificationPermission()

        if #available(iOS 26.0, *) {
            submitContinuedTask()
        } else {
            startSilentAudioFallback()
        }
    }

    func update(doneBytes: UInt64, totalBytes: UInt64) {
        let total = Int64(clamping: totalBytes)
        let completed = Int64(clamping: min(doneBytes, totalBytes))
        let fraction = total > 0 ? min(1, max(0, Double(completed) / Double(total))) : 0
        latestActivityState = SteamDownloadActivityAttributes.ContentState(
            completedBytes: completed, totalBytes: total, progress: fraction, status: "Downloading"
        )
        Task { @MainActor in
            await liveActivity?.update(ActivityContent(state: latestActivityState, staleDate: nil))
        }
        guard #available(iOS 26.0, *), let task = continuedTask as? BGContinuedProcessingTask else { return }
        let backgroundTotal = Int64(clamping: max(totalBytes, 1))
        if task.progress.totalUnitCount != backgroundTotal {
            task.progress.totalUnitCount = backgroundTotal
        }
        task.progress.completedUnitCount = Int64(clamping: min(doneBytes, totalBytes))
    }

    func finish(success: Bool, message: String? = nil) {
        guard isActive else { return }
        let wasBackgrounded = UIApplication.shared.applicationState != .active
        isActive = false
        expiration = nil
        stopSilentAudio()
        endLiveActivity(success: success)

        if #available(iOS 26.0, *), let task = continuedTask as? BGContinuedProcessingTask {
            task.setTaskCompleted(success: success)
            continuedTask = nil
        }

        guard wasBackgrounded else { return }
        let title = success ? "Download complete" : "Download stopped"
        let body = message ?? (success ? "\(downloadName) is ready." : "\(downloadName) did not finish.")
        postNotification(title: title, body: body)
    }

    private func beginLiveActivity(appID: UInt32, gameName: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            SteamLog.event("[live-activity] Live Activities are disabled by the user or system")
            return
        }
        let attributes = SteamDownloadActivityAttributes(appID: appID, gameName: gameName)
        let initialState = latestActivityState
        Task { @MainActor in
            do {
                let activity = try Activity.request(
                    attributes: attributes,
                    content: ActivityContent(state: initialState, staleDate: nil),
                    pushType: nil
                )
                guard self.isActive else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                    return
                }
                self.liveActivity = activity
                SteamLog.event("[live-activity] Download Live Activity started for appID=\(appID)")
                if self.latestActivityState != initialState {
                    await activity.update(ActivityContent(state: self.latestActivityState, staleDate: nil))
                }
            } catch {
                SteamLog.event("[live-activity] Could not start download Live Activity: \(error.localizedDescription)")
            }
        }
    }

    private func endLiveActivity(success: Bool) {
        guard let activity = liveActivity else { return }
        liveActivity = nil
        var finalState = latestActivityState
        finalState.status = success ? "Complete" : "Paused"
        if success { finalState.progress = 1 }
        Task { @MainActor in
            await activity.end(
                ActivityContent(state: finalState, staleDate: nil),
                dismissalPolicy: .after(Date().addingTimeInterval(8))
            )
        }
    }

    @available(iOS 26.0, *)
    private func submitContinuedTask() {
        guard !registrationAttempted else { return }
        registrationAttempted = true

        let registered = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: taskIdentifier,
            using: .main
        ) { [weak self] task in
            guard let continued = task as? BGContinuedProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            MainActor.assumeIsolated {
                self?.attach(continued)
            }
        }

        guard registered else {
            SteamLog.event("[bg-download] continued-processing registration failed; using audio fallback")
            startSilentAudioFallback()
            return
        }

        let request = BGContinuedProcessingTaskRequest(
            identifier: taskIdentifier,
            title: "Downloading \(downloadName)",
            subtitle: "SteamVault game download"
        )
        request.strategy = .fail

        do {
            try BGTaskScheduler.shared.submit(request)
            SteamLog.event("[bg-download] continued-processing request submitted")
        } catch {
            SteamLog.event("[bg-download] continued-processing request refused; using audio fallback: \(error.localizedDescription)")
            startSilentAudioFallback()
        }
    }

    @available(iOS 26.0, *)
    private func attach(_ task: BGContinuedProcessingTask) {
        guard isActive else {
            task.setTaskCompleted(success: false)
            return
        }
        continuedTask = task
        task.progress.totalUnitCount = 1
        task.expirationHandler = { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.isActive else { return }
                    SteamLog.event("[bg-download] continued-processing task expired; pausing download")
                    (self.continuedTask as? BGContinuedProcessingTask)?.setTaskCompleted(success: false)
                    self.continuedTask = nil
                    self.stopSilentAudio()
                    self.isActive = false
                    let callback = self.expiration
                    self.expiration = nil
                    self.postNotification(title: "Download paused", body: "Open SteamVault to resume \(self.downloadName).")
                    callback?()
                }
            }
        }
        SteamLog.event("[bg-download] continued-processing task started")
    }

    // Compatibility path for iOS 17–25. This is intentionally active only
    // during an explicitly user-started download and is stopped immediately
    // when that download ends. iOS may still interrupt or terminate it.
    private func startSilentAudioFallback() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let sampleRate: UInt32 = 8_000
            let sampleCount: UInt32 = 8_000
            let dataSize = sampleCount * 2
            let chunkSize = 36 + dataSize
            let byteRate = sampleRate * 2
            var wav = Data()
            wav.append(contentsOf: "RIFF".utf8)
            withUnsafeBytes(of: chunkSize.littleEndian) { wav.append(contentsOf: $0) }
            wav.append(contentsOf: "WAVEfmt ".utf8)
            withUnsafeBytes(of: UInt32(16).littleEndian) { wav.append(contentsOf: $0) }
            withUnsafeBytes(of: UInt16(1).littleEndian) { wav.append(contentsOf: $0) }
            withUnsafeBytes(of: UInt16(1).littleEndian) { wav.append(contentsOf: $0) }
            withUnsafeBytes(of: sampleRate.littleEndian) { wav.append(contentsOf: $0) }
            withUnsafeBytes(of: byteRate.littleEndian) { wav.append(contentsOf: $0) }
            withUnsafeBytes(of: UInt16(2).littleEndian) { wav.append(contentsOf: $0) }
            withUnsafeBytes(of: UInt16(16).littleEndian) { wav.append(contentsOf: $0) }
            wav.append(contentsOf: "data".utf8)
            withUnsafeBytes(of: dataSize.littleEndian) { wav.append(contentsOf: $0) }
            wav.append(Data(repeating: 0, count: Int(dataSize)))

            let player = try AVAudioPlayer(data: wav)
            player.numberOfLoops = -1
            player.volume = 0
            player.prepareToPlay()
            guard player.play() else {
                throw NSError(domain: "SteamVault.BackgroundAudio", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "Silent audio could not start."])
            }
            audioPlayer = player
            SteamLog.event("[bg-download] legacy silent-audio fallback started")
        } catch {
            SteamLog.event("[bg-download] legacy background audio unavailable: \(error.localizedDescription)")
        }
    }

    private func stopSilentAudio() {
        guard let player = audioPlayer else { return }
        player.stop()
        audioPlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func requestNotificationPermission() {
        guard !notificationPermissionRequested else { return }
        notificationPermissionRequested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            SteamLog.event("[bg-download] notification permission granted=\(granted)")
        }
    }

    private func postNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "steamvault.download.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
