import Foundation

public struct FormattedField: Equatable, Codable {
    public var key: String
    public var label: String
    public var text: String

    public init(key: String, label: String, text: String) {
        self.key = key
        self.label = label
        self.text = text
    }
}

public struct FormattedFix: Equatable, Codable {
    public var fields: [FormattedField]
    /// 水平精度为负时，经纬度数字仍然显示，旁边加上这句说明。
    public var coordinateNote: String?
    public var sourceSummary: String

    public init(fields: [FormattedField], coordinateNote: String?, sourceSummary: String) {
        self.fields = fields
        self.coordinateNote = coordinateNote
        self.sourceSummary = sourceSummary
    }

    public func text(for key: String) -> String? {
        fields.first { $0.key == key }?.text
    }
}

public func ageSeconds(timestamp: Date, now: Date) -> TimeInterval {
    now.timeIntervalSince(timestamp)
}

/// 界面用的读数。负的无效哨兵显示为「无效」，缺失显示为「未提供」。
/// 原始数字留在 `LocationSample` 和日志文件里，这里不改它们。
public func formatFix(_ sample: LocationSample, now: Date) -> FormattedFix {
    let verticalInvalid = !sample.verticalAccuracy.isFinite || sample.verticalAccuracy < 0
    let speedInvalid = invalidMotion(sample.speed, accuracy: sample.speedAccuracy)
    let courseInvalid = invalidMotion(sample.course, accuracy: sample.courseAccuracy)
    var note: String?
    if !sample.horizontalAccuracy.isFinite || sample.horizontalAccuracy < 0 {
        note = "水平精度为负或不是有限数，系统认为这一组经纬度无效。"
    }

    let fields = [
        FormattedField(key: "latitude", label: "纬度", text: formatDegrees(sample.latitude)),
        FormattedField(key: "longitude", label: "经度", text: formatDegrees(sample.longitude)),
        FormattedField(key: "horizontalAccuracy", label: "水平精度", text: formatMeters(sample.horizontalAccuracy)),
        FormattedField(key: "verticalAccuracy", label: "垂直精度", text: formatMeters(sample.verticalAccuracy)),
        FormattedField(key: "altitude", label: "海拔", text: formatAltitude(sample.altitude, verticalInvalid: verticalInvalid)),
        FormattedField(
            key: "ellipsoidalAltitude",
            label: "椭球高",
            text: formatOptionalAltitude(sample.ellipsoidalAltitude, verticalInvalid: verticalInvalid)
        ),
        FormattedField(key: "speed", label: "速度", text: speedInvalid ? "无效" : formatSpeed(sample.speed)),
        FormattedField(key: "speedAccuracy", label: "速度精度", text: formatMetersPerSecond(sample.speedAccuracy)),
        FormattedField(key: "course", label: "方向", text: courseInvalid ? "无效" : formatCourse(sample.course)),
        FormattedField(key: "courseAccuracy", label: "方向精度", text: formatDegreesAccuracy(sample.courseAccuracy)),
        FormattedField(key: "timestamp", label: "定位时间", text: LogDate.string(from: sample.timestamp)),
        FormattedField(key: "receivedAt", label: "收到时间", text: LogDate.string(from: sample.receivedAt)),
        FormattedField(key: "age", label: "距现在", text: formatAge(seconds: ageSeconds(timestamp: sample.timestamp, now: now))),
        FormattedField(key: "floor", label: "楼层", text: formatFloor(sample.floorLevel)),
        FormattedField(key: "simulatedBySoftware", label: "软件模拟", text: formatFlag(sample.source.isSimulatedBySoftware)),
        FormattedField(key: "producedByAccessory", label: "外设产生", text: formatFlag(sample.source.isProducedByAccessory))
    ]
    return FormattedFix(fields: fields, coordinateNote: note, sourceSummary: sourceSummary(sample.source))
}

/// 屏幕上的「原始值」行。负值保持数字，不换成「无效」。
public func rawLogLine(_ sample: LocationSample) -> String {
    let ellipsoid = sample.ellipsoidalAltitude.map { formatRaw($0) } ?? "未提供"
    let floor = sample.floorLevel.map(String.init) ?? "未提供"
    return [
        "纬度 \(formatRaw(sample.latitude))",
        "经度 \(formatRaw(sample.longitude))",
        "水平精度 \(formatRaw(sample.horizontalAccuracy))",
        "垂直精度 \(formatRaw(sample.verticalAccuracy))",
        "海拔 \(formatRaw(sample.altitude))",
        "椭球高 \(ellipsoid)",
        "速度 \(formatRaw(sample.speed))",
        "速度精度 \(formatRaw(sample.speedAccuracy))",
        "方向 \(formatRaw(sample.course))",
        "方向精度 \(formatRaw(sample.courseAccuracy))",
        "楼层 \(floor)",
        "软件模拟 \(formatFlag(sample.source.isSimulatedBySoftware))",
        "外设产生 \(formatFlag(sample.source.isProducedByAccessory))",
        "定位时间 \(LogDate.string(from: sample.timestamp))"
    ].joined(separator: " ")
}

public func formatAge(seconds: TimeInterval) -> String {
    guard seconds.isFinite else { return "无效" }
    if seconds < 0 {
        return "超前 \(formatNumber(-seconds, decimals: 1)) 秒"
    }
    return "\(formatNumber(seconds, decimals: 1)) 秒"
}

private func invalidMotion(_ value: Double, accuracy: Double) -> Bool {
    !value.isFinite || value < 0 || !accuracy.isFinite || accuracy < 0
}

private func formatDegrees(_ value: Double) -> String {
    guard value.isFinite else { return "无效" }
    return formatNumber(value, decimals: 7) + "°"
}

private func formatMeters(_ value: Double) -> String {
    guard value.isFinite, value >= 0 else { return "无效" }
    return formatNumber(value, decimals: 1) + " 米"
}

private func formatMetersPerSecond(_ value: Double) -> String {
    guard value.isFinite, value >= 0 else { return "无效" }
    return formatNumber(value, decimals: 2) + " 米/秒"
}

private func formatSpeed(_ value: Double) -> String {
    formatNumber(value, decimals: 2) + " 米/秒"
}

private func formatCourse(_ value: Double) -> String {
    formatNumber(value, decimals: 1) + "°"
}

private func formatDegreesAccuracy(_ value: Double) -> String {
    guard value.isFinite, value >= 0 else { return "无效" }
    return formatNumber(value, decimals: 1) + "°"
}

/// 海拔可以为负（海平面以下）。垂直精度为负时，按本程序的显示约定把高度写成「无效」。
/// 苹果文档写的是垂直精度为负则 altitude 无效；椭球高在这里一并隐藏数字，原始值仍在日志里。
private func formatAltitude(_ value: Double, verticalInvalid: Bool) -> String {
    if verticalInvalid || !value.isFinite { return "无效" }
    return formatNumber(value, decimals: 1) + " 米"
}

private func formatOptionalAltitude(_ value: Double?, verticalInvalid: Bool) -> String {
    guard let value else { return "未提供" }
    return formatAltitude(value, verticalInvalid: verticalInvalid)
}

private func formatFloor(_ level: Int?) -> String {
    guard let level else { return "未提供" }
    return String(level)
}

private func formatFlag(_ value: Bool?) -> String {
    switch value {
    case nil:
        return "未提供"
    case true?:
        return "是"
    case false?:
        return "否"
    }
}

private func sourceSummary(_ source: SourceInformationState) -> String {
    switch source {
    case .absent:
        return "系统未提供 sourceInformation"
    case .present(true, true):
        return "系统标记为软件模拟，且由外设产生"
    case .present(true, false):
        return "系统标记为软件模拟"
    case .present(false, true):
        return "系统标记为外设产生"
    case .present(false, false):
        return "系统未标记为软件模拟或外设产生"
    }
}

private func formatNumber(_ value: Double, decimals: Int) -> String {
    String(format: "%.\(decimals)f", locale: Locale(identifier: "en_US_POSIX"), value)
}

private func formatRaw(_ value: Double) -> String {
    guard value.isFinite else { return "无效" }
    return String(format: "%.7f", locale: Locale(identifier: "en_US_POSIX"), value)
}
