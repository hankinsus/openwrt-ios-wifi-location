import CoreLocation
import Darwin
import Foundation
import UIKit

/// 只接收 Core Location 回调，把字段原样记下来。
/// `startUpdatingLocation` 开始听，`stopUpdatingLocation` 停止听。
/// 这里没有设置、覆盖或清除系统定位的调用，也不改 isSimulatedBySoftware / isProducedByAccessory。
final class LocationSessionModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    /// 必须和 Info.plist 里 NSLocationTemporaryUsageDescriptionDictionary 的键一致。
    static let precisePurposeKey = "MeasureFix"

    @Published private(set) var authorization = authorizationCopy(status: .notDetermined, precise: nil)
    @Published private(set) var recording = false
    @Published private(set) var activityLine = "还没有开始。"
    @Published private(set) var latest: LocationSample?
    @Published private(set) var transitions: [SourceTransitionEvent] = []
    @Published private(set) var rawLines: [String] = []
    @Published private(set) var fixCount = 0
    @Published private(set) var hasFile = false
    @Published private(set) var canRequestPrecise = false
    @Published private(set) var exportURLs: [URL] = []
    @Published var lastError: String?

    private let manager = CLLocationManager()
    private var log: SessionLog?
    private var store: SessionFileLog?
    private var wantsRecording = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .other
        // 前台测量时不要自动暂停回调。这只影响本程序听不听，不改系统定位。
        manager.pausesLocationUpdatesAutomatically = false
        refreshAuthorization()
    }

    func startRecording() {
        lastError = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            wantsRecording = true
            activityLine = "正在向系统请求使用期间的定位。"
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            beginUpdates()
        case .denied, .restricted:
            wantsRecording = false
            refreshAuthorization()
        @unknown default:
            wantsRecording = false
            refreshAuthorization()
        }
    }

    func stopRecording() {
        wantsRecording = false
        manager.stopUpdatingLocation()
        recording = false
        store?.synchronize()
        activityLine = "已停止接收。系统定位没有被这个按钮修改。"
    }

    func clearLog() {
        stopRecording()
        latest = nil
        transitions = []
        rawLines = []
        fixCount = 0
        log = nil
        exportURLs = []
        do {
            try store?.removeFiles()
            lastError = nil
        } catch {
            lastError = "清空文件失败：\(error.localizedDescription)"
        }
        store = nil
        hasFile = false
        activityLine = "这一份日志已清空。系统定位没有被修改。"
    }

    func requestPrecise() {
        manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: Self.precisePurposeKey) { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.refreshAuthorization()
                if let error {
                    self.lastError = "精确位置请求没有成功：\(error.localizedDescription)"
                }
            }
        }
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    func prepareExport() {
        guard let store else {
            exportURLs = []
            lastError = "还没有日志文件。"
            return
        }
        do {
            store.synchronize()
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("location-logger-export-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let jsonl = folder.appendingPathComponent(store.jsonlURL.lastPathComponent)
            let csv = folder.appendingPathComponent(store.csvURL.lastPathComponent)
            try FileManager.default.copyItem(at: store.jsonlURL, to: jsonl)
            try FileManager.default.copyItem(at: store.csvURL, to: csv)
            exportURLs = [jsonl, csv]
            lastError = nil
        } catch {
            exportURLs = []
            lastError = "导出失败：\(error.localizedDescription)"
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refreshAuthorization()
        guard wantsRecording else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            beginUpdates()
        case .denied, .restricted:
            wantsRecording = false
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for location in locations {
            accept(LocationSample(location: location, receivedAt: Date()))
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let text: String
        if let clError = error as? CLError {
            text = "定位回调失败（CLError \(clError.code.rawValue)）：\(clError.localizedDescription)"
        } else {
            text = "定位回调失败：\(error.localizedDescription)"
        }
        lastError = text
        try? store?.appendError(text)
    }

    private func beginUpdates() {
        guard !recording else { return }
        let started = Date()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        let header = SessionHeader(
            sessionID: LogDate.makeSessionID(startedAt: started, unique: UUID().uuidString),
            startedAt: started,
            device: SessionDeviceInfo(
                model: UIDevice.current.model,
                machineIdentifier: machineIdentifier(),
                systemName: UIDevice.current.systemName,
                systemVersion: UIDevice.current.systemVersion
            ),
            bundleIdentifier: Bundle.main.bundleIdentifier ?? "local.locationlogger.app",
            appVersion: version
        )
        log = SessionLog(header: header)
        latest = nil
        transitions = []
        rawLines = []
        fixCount = 0
        do {
            store = try SessionFileLog(directory: try documentsDirectory(), header: header)
            hasFile = true
        } catch {
            store = nil
            hasFile = false
            lastError = "日志文件没有建成，屏幕上仍会显示：\(error.localizedDescription)"
        }
        recording = true
        wantsRecording = true
        activityLine = "正在接收系统定位。"
        manager.startUpdatingLocation()
    }

    private func accept(_ sample: LocationSample) {
        guard var log else { return }
        let event = log.append(sample)
        self.log = log
        latest = sample
        fixCount = log.fixes.count
        transitions = log.transitions
        rawLines.append(rawLogLine(sample))
        if rawLines.count > 30 {
            rawLines.removeFirst(rawLines.count - 30)
        }
        do {
            try store?.appendFix(sample)
            if let event {
                try store?.appendTransition(event)
            }
        } catch {
            lastError = "写入日志失败：\(error.localizedDescription)"
        }
    }

    private func refreshAuthorization() {
        let status = manager.authorizationStatus
        let precise: Bool?
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            precise = manager.accuracyAuthorization == .fullAccuracy
            canRequestPrecise = manager.accuracyAuthorization == .reducedAccuracy
        default:
            precise = nil
            canRequestPrecise = false
        }
        authorization = authorizationCopy(status: reading(for: status), precise: precise)
    }

    private func reading(for status: CLAuthorizationStatus) -> AuthorizationReading {
        switch status {
        case .notDetermined:
            return .notDetermined
        case .restricted:
            return .restricted
        case .denied:
            return .denied
        case .authorizedWhenInUse:
            return .whenInUse
        case .authorizedAlways:
            return .always
        @unknown default:
            return .unknown(Int(status.rawValue))
        }
    }

    private func documentsDirectory() throws -> URL {
        let root = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return root.appendingPathComponent("LocationLogger", isDirectory: true)
    }
}

/// 硬件标识，例如 iPhone8,2。不读用户起的设备名。
private func machineIdentifier() -> String {
    var systemInfo = utsname()
    uname(&systemInfo)
    return withUnsafeBytes(of: &systemInfo.machine) { raw in
        let bytes = raw.prefix { $0 != 0 }
        return String(decoding: bytes, as: UTF8.self)
    }
}
