import SwiftUI
import Darwin
import MachO

/// Lightweight, opt-in diagnostics overlay. CPU is measured for the SteamVault process;
/// iOS does not expose a general-purpose system GPU-utilization percentage.
struct DebugPerformanceOverlay: View {
    @State private var memoryBytes: UInt64 = 0
    @State private var cpuPercent: Double?
    @State private var thermalState = ProcessInfo.processInfo.thermalState
    @State private var previousCPUSeconds: Double?
    @State private var previousSampleTime = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Circle().fill(Color.green).frame(width: 7, height: 7)
                Text("STEAMVAULT DEBUG").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1.1)
            }
            metric("MEMORY", value: ByteCountFormatter.string(fromByteCount: Int64(memoryBytes), countStyle: .memory))
            metric("APP CPU", value: cpuPercent.map { String(format: "%.1f%%", $0) } ?? "Sampling…")
            metric("GPU", value: "Not instrumented")
            metric("THERMAL", value: thermalLabel)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.primary.opacity(0.10)))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .fixedSize(horizontal: true, vertical: true)
        .task {
            while !Task.isCancelled {
                sample()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("SteamVault performance diagnostics")
    }

    private var thermalLabel: String {
        switch thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    private func metric(_ name: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 10, weight: .semibold, design: .monospaced)).monospacedDigit()
        }
    }

    private func sample() {
        memoryBytes = Self.physicalFootprint()
        thermalState = ProcessInfo.processInfo.thermalState
        let now = Date()
        let cpu = Self.processCPUSeconds()
        let elapsed = now.timeIntervalSince(previousSampleTime)
        if let previousCPUSeconds, elapsed > 0 {
            cpuPercent = max(0, min(100, (cpu - previousCPUSeconds) / elapsed * 100))
        }
        previousCPUSeconds = cpu
        previousSampleTime = now
    }

    private static func physicalFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let capacity = Int(count)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? UInt64(info.phys_footprint) : 0
    }

    private static func processCPUSeconds() -> Double {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000
        return user + system
    }
}
