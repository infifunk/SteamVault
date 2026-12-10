import ActivityKit
import SwiftUI
import WidgetKit

@main
struct SteamVaultLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        SteamVaultDownloadLiveActivity()
    }
}

struct SteamVaultDownloadLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SteamDownloadActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.tint)
                    Text("SteamVault")
                        .font(.headline)
                    Spacer()
                    Text(context.state.status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(context.attributes.gameName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                ProgressView(value: context.state.progress)
                    .tint(.accentColor)
                HStack {
                    Text(ByteCountFormatter.string(fromByteCount: context.state.completedBytes, countStyle: .file))
                    Spacer()
                    Text("\(Int(context.state.progress * 100))%")
                        .monospacedDigit()
                    if context.state.totalBytes > 0 {
                        Text("of " + ByteCountFormatter.string(fromByteCount: context.state.totalBytes, countStyle: .file))
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .padding()
            .activityBackgroundTint(Color(.secondarySystemBackground))
            .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(.tint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(Int(context.state.progress * 100))%")
                        .font(.title3.monospacedDigit())
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.gameName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(value: context.state.progress)
                        .tint(.accentColor)
                }
            } compactLeading: {
                Image(systemName: "arrow.down.circle.fill")
            } compactTrailing: {
                Text("\(Int(context.state.progress * 100))%")
                    .font(.caption2.monospacedDigit())
            } minimal: {
                Image(systemName: "arrow.down.circle.fill")
            }
            .keylineTint(.accentColor)
        }
    }
}
