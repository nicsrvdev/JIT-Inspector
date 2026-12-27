import Foundation
import UIKit

/// 当前设备信息快照。只用公开 API，不取序列号、UDID 等私有标识。
struct DeviceSnapshot: Codable {
    let deviceName: String
    let model: String
    let localizedModel: String
    let machineIdentifier: String
    let systemName: String
    let systemVersion: String
    let systemBuild: String
    let darwinVersion: String
    let vendorIdentifier: String
    let userInterfaceIdiom: String
    let isSimulator: Bool
    let screenSizePoints: String
    let screenSizePixels: String
    let screenScale: String
    let nativeScale: String
    let maximumFramesPerSecond: Int
    let physicalMemory: String
    let processorCount: Int
    let activeProcessorCount: Int
    let totalStorage: String
    let availableStorage: String
    let batteryLevel: String
    let batteryState: String
    let lowPowerMode: Bool
    let thermalState: String
    let localeIdentifier: String
    let preferredLanguage: String
    let timeZone: String
    let collectedAt: String

    enum CodingKeys: String, CodingKey {
        case deviceName = "device_name"
        case model
        case localizedModel = "localized_model"
        case machineIdentifier = "machine_identifier"
        case systemName = "system_name"
        case systemVersion = "system_version"
        case systemBuild = "system_build"
        case darwinVersion = "darwin_version"
        case vendorIdentifier = "vendor_identifier"
        case userInterfaceIdiom = "user_interface_idiom"
        case isSimulator = "is_simulator"
        case screenSizePoints = "screen_size_points"
        case screenSizePixels = "screen_size_pixels"
        case screenScale = "screen_scale"
        case nativeScale = "native_scale"
        case maximumFramesPerSecond = "maximum_frames_per_second"
        case physicalMemory = "physical_memory"
        case processorCount = "processor_count"
        case activeProcessorCount = "active_processor_count"
        case totalStorage = "total_storage"
        case availableStorage = "available_storage"
        case batteryLevel = "battery_level"
        case batteryState = "battery_state"
        case lowPowerMode = "low_power_mode"
        case thermalState = "thermal_state"
        case localeIdentifier = "locale_identifier"
        case preferredLanguage = "preferred_language"
        case timeZone = "time_zone"
        case collectedAt = "collected_at"
    }
}

@MainActor
enum DeviceInfoProvider {
    /// 冷启动时由 ViewModel 初始化调用，无需用户点按。
    static func current() -> DeviceSnapshot {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let screen = currentScreen()
        let processInfo = ProcessInfo.processInfo
        let storage = storageCapacity()

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        return DeviceSnapshot(
            deviceName: device.name,
            model: device.model,
            localizedModel: device.localizedModel,
            machineIdentifier: machineIdentifier(),
            systemName: device.systemName,
            systemVersion: device.systemVersion,
            systemBuild: sysctlString("kern.osversion") ?? "Unknown",
            darwinVersion: sysctlString("kern.osrelease") ?? "Unknown",
            vendorIdentifier: device.identifierForVendor?.uuidString ?? "Unknown",
            userInterfaceIdiom: idiomName(device.userInterfaceIdiom),
            isSimulator: isSimulator,
            screenSizePoints: screen.map {
                "\(Int($0.bounds.width.rounded())) × \(Int($0.bounds.height.rounded())) pt"
            } ?? "Unknown",
            screenSizePixels: screen.map {
                "\(Int($0.nativeBounds.width.rounded())) × \(Int($0.nativeBounds.height.rounded())) px"
            } ?? "Unknown",
            screenScale: screen.map { formatScale($0.scale) } ?? "Unknown",
            nativeScale: screen.map { formatScale($0.nativeScale) } ?? "Unknown",
            maximumFramesPerSecond: screen?.maximumFramesPerSecond ?? 0,
            physicalMemory: byteCount(Int64(clamping: processInfo.physicalMemory)),
            processorCount: processInfo.processorCount,
            activeProcessorCount: processInfo.activeProcessorCount,
            totalStorage: storage.total.map(byteCount) ?? "Unknown",
            availableStorage: storage.available.map(byteCount) ?? "Unknown",
            batteryLevel: device.batteryLevel >= 0
                ? "\(Int((device.batteryLevel * 100).rounded()))%"
                : "Unknown",
            batteryState: batteryStateName(device.batteryState),
            lowPowerMode: processInfo.isLowPowerModeEnabled,
            thermalState: thermalStateName(processInfo.thermalState),
            localeIdentifier: Locale.current.identifier,
            preferredLanguage: Locale.preferredLanguages.first ?? "Unknown",
            timeZone: timeZoneDescription(),
            collectedAt: formatter.string(from: Date())
        )
    }

    // MARK: - 私有

    private static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    private static func currentScreen() -> UIScreen? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.screen
            ?? UIApplication.shared.connectedScenes
                .compactMap { ($0 as? UIWindowScene)?.screen }
                .first
            ?? UIScreen.main
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    private static func storageCapacity() -> (total: Int64?, available: Int64?) {
        guard let documents = FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask).first,
            let values = try? documents.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey
            ]) else {
            return (nil, nil)
        }
        return (
            values.volumeTotalCapacity.map(Int64.init),
            values.volumeAvailableCapacityForImportantUsage
        )
    }

    private static func byteCount(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private static func formatScale(_ scale: CGFloat) -> String {
        scale.truncatingRemainder(dividingBy: 1) == 0
            ? "\(Int(scale))x"
            : String(format: "%.2fx", Double(scale))
    }

    private static func idiomName(_ idiom: UIUserInterfaceIdiom) -> String {
        switch idiom {
        case .phone: return "iPhone"
        case .pad: return "iPad"
        case .tv: return "Apple TV"
        case .carPlay: return "CarPlay"
        case .mac: return "Mac"
        default: return "Unknown (\(idiom.rawValue))"
        }
    }

    private static func batteryStateName(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .unplugged: return "未充电"
        case .charging: return "充电中"
        case .full: return "已充满"
        case .unknown: return "Unknown"
        @unknown default: return "Unknown"
        }
    }

    private static func thermalStateName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "正常"
        case .fair: return "轻微发热"
        case .serious: return "明显发热"
        case .critical: return "严重发热"
        @unknown default: return "Unknown"
        }
    }

    private static func timeZoneDescription() -> String {
        let timeZone = TimeZone.current
        let hours = Double(timeZone.secondsFromGMT()) / 3600
        let offset = hours.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "UTC%+d", Int(hours))
            : String(format: "UTC%+.1f", hours)
        return "\(timeZone.identifier) (\(offset))"
    }
}
