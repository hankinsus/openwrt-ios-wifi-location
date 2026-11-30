import Foundation

public enum SessionNote {
    public static let readOnly = "只读观察 Core Location。不设置、不覆盖、不清除系统定位，也不改写 isSimulatedBySoftware 或 isProducedByAccessory。"
}

public struct SessionDeviceInfo: Equatable {
    public var model: String
    public var machineIdentifier: String
    public var systemName: String
    public var systemVersion: String

    public init(model: String, machineIdentifier: String, systemName: String, systemVersion: String) {
        self.model = model
        self.machineIdentifier = machineIdentifier
        self.systemName = systemName
        self.systemVersion = systemVersion
    }
}

public struct SessionHeader: Equatable {
    public var sessionID: String
    public var startedAt: Date
    public var device: SessionDeviceInfo
    public var bundleIdentifier: String
    public var appVersion: String
    public var note: String

    public init(
        sessionID: String,
        startedAt: Date,
        device: SessionDeviceInfo,
        bundleIdentifier: String,
        appVersion: String,
        note: String = SessionNote.readOnly
    ) {
        self.sessionID = sessionID
        self.startedAt = startedAt
        self.device = device
        self.bundleIdentifier = bundleIdentifier
        self.appVersion = appVersion
        self.note = note
    }
}

public struct SessionLog {
    public private(set) var header: SessionHeader
    public private(set) var fixes: [LocationSample] = []
    public private(set) var transitions: [SourceTransitionEvent] = []
    private var detector = TransitionDetector()

    public init(header: SessionHeader) {
        self.header = header
    }

    @discardableResult
    public mutating func append(_ sample: LocationSample) -> SourceTransitionEvent? {
        fixes.append(sample)
        guard let event = detector.observe(sample) else { return nil }
        transitions.append(event)
        return event
    }
}

public struct SessionLine: Equatable {
    public var type: String
    public var sessionID: String
    public var startedAt: String?
    public var deviceModel: String?
    public var machineIdentifier: String?
    public var systemName: String?
    public var systemVersion: String?
    public var bundleIdentifier: String?
    public var appVersion: String?
    public var note: String?
    public var sample: LocationSample?
    public var formatted: FormattedFix?
    public var transition: SourceTransitionEvent?
    public var message: String?

    public init(
        type: String,
        sessionID: String,
        startedAt: String? = nil,
        deviceModel: String? = nil,
        machineIdentifier: String? = nil,
        systemName: String? = nil,
        systemVersion: String? = nil,
        bundleIdentifier: String? = nil,
        appVersion: String? = nil,
        note: String? = nil,
        sample: LocationSample? = nil,
        formatted: FormattedFix? = nil,
        transition: SourceTransitionEvent? = nil,
        message: String? = nil
    ) {
        self.type = type
        self.sessionID = sessionID
        self.startedAt = startedAt
        self.deviceModel = deviceModel
        self.machineIdentifier = machineIdentifier
        self.systemName = systemName
        self.systemVersion = systemVersion
        self.bundleIdentifier = bundleIdentifier
        self.appVersion = appVersion
        self.note = note
        self.sample = sample
        self.formatted = formatted
        self.transition = transition
        self.message = message
    }
}

extension SessionLine: Codable {
    private enum CodingKeys: String, CodingKey {
        case type
        case sessionID
        case startedAt
        case deviceModel
        case machineIdentifier
        case systemName
        case systemVersion
        case bundleIdentifier
        case appVersion
        case note
        case sample
        case formatted
        case transition
        case message
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(sessionID, forKey: .sessionID)
        try container.encodeIfPresent(startedAt, forKey: .startedAt)
        try container.encodeIfPresent(deviceModel, forKey: .deviceModel)
        try container.encodeIfPresent(machineIdentifier, forKey: .machineIdentifier)
        try container.encodeIfPresent(systemName, forKey: .systemName)
        try container.encodeIfPresent(systemVersion, forKey: .systemVersion)
        try container.encodeIfPresent(bundleIdentifier, forKey: .bundleIdentifier)
        try container.encodeIfPresent(appVersion, forKey: .appVersion)
        try container.encodeIfPresent(note, forKey: .note)
        try container.encodeIfPresent(sample, forKey: .sample)
        try container.encodeIfPresent(formatted, forKey: .formatted)
        try container.encodeIfPresent(transition, forKey: .transition)
        try container.encodeIfPresent(message, forKey: .message)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        sessionID = try container.decode(String.self, forKey: .sessionID)
        startedAt = try container.decodeIfPresent(String.self, forKey: .startedAt)
        deviceModel = try container.decodeIfPresent(String.self, forKey: .deviceModel)
        machineIdentifier = try container.decodeIfPresent(String.self, forKey: .machineIdentifier)
        systemName = try container.decodeIfPresent(String.self, forKey: .systemName)
        systemVersion = try container.decodeIfPresent(String.self, forKey: .systemVersion)
        bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        appVersion = try container.decodeIfPresent(String.self, forKey: .appVersion)
        note = try container.decodeIfPresent(String.self, forKey: .note)
        sample = try container.decodeIfPresent(LocationSample.self, forKey: .sample)
        formatted = try container.decodeIfPresent(FormattedFix.self, forKey: .formatted)
        transition = try container.decodeIfPresent(SourceTransitionEvent.self, forKey: .transition)
        message = try container.decodeIfPresent(String.self, forKey: .message)
    }
}

public enum SessionCodec {
    public static func encode(_ line: SessionLine) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(line)
        var text = String(decoding: data, as: UTF8.self)
        if !text.hasSuffix("\n") {
            text.append("\n")
        }
        return text
    }

    public static func decode(_ line: String) throws -> SessionLine {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8) else {
            throw SessionLogError.unreadable
        }
        return try JSONDecoder().decode(SessionLine.self, from: data)
    }

    public static func headerLine(_ header: SessionHeader) -> SessionLine {
        SessionLine(
            type: "header",
            sessionID: header.sessionID,
            startedAt: LogDate.string(from: header.startedAt),
            deviceModel: header.device.model,
            machineIdentifier: header.device.machineIdentifier,
            systemName: header.device.systemName,
            systemVersion: header.device.systemVersion,
            bundleIdentifier: header.bundleIdentifier,
            appVersion: header.appVersion,
            note: header.note
        )
    }

    public static func fixLine(sessionID: String, sample: LocationSample, now: Date) -> SessionLine {
        SessionLine(
            type: "fix",
            sessionID: sessionID,
            sample: sample,
            formatted: formatFix(sample, now: now)
        )
    }

    public static func transitionLine(sessionID: String, event: SourceTransitionEvent) -> SessionLine {
        SessionLine(type: "transition", sessionID: sessionID, transition: event)
    }

    public static func errorLine(sessionID: String, message: String) -> SessionLine {
        SessionLine(type: "error", sessionID: sessionID, message: message)
    }
}

public enum SessionLogError: Error, Equatable {
    case closed
    case unreadable
}

public enum SessionCSV {
    public static let header = [
        "type", "sessionID", "locationTimestamp", "receivedAt",
        "latitude", "longitude", "horizontalAccuracy", "verticalAccuracy",
        "altitude", "ellipsoidalAltitude", "speed", "speedAccuracy",
        "course", "courseAccuracy", "floorLevel",
        "sourceKind", "isSimulatedBySoftware", "isProducedByAccessory",
        "transition", "text",
        "deviceModel", "machineIdentifier", "systemName", "systemVersion",
        "message"
    ].joined(separator: ",")

    public static func row(_ line: SessionLine) -> String {
        let sample = line.sample
        let transition = line.transition
        let cells = [
            line.type,
            line.sessionID,
            csvTime(sample?.timestamp ?? transition?.locationTimestamp),
            csvTime(sample?.receivedAt ?? transition?.receivedAt),
            csvNumber(sample?.latitude),
            csvNumber(sample?.longitude),
            csvNumber(sample?.horizontalAccuracy),
            csvNumber(sample?.verticalAccuracy),
            csvNumber(sample?.altitude),
            csvNumber(sample?.ellipsoidalAltitude),
            csvNumber(sample?.speed),
            csvNumber(sample?.speedAccuracy),
            csvNumber(sample?.course),
            csvNumber(sample?.courseAccuracy),
            sample?.floorLevel.map(String.init) ?? "",
            sourceKind(sample?.source ?? transition?.current),
            csvFlag(sample?.source.isSimulatedBySoftware ?? transition?.current.isSimulatedBySoftware),
            csvFlag(sample?.source.isProducedByAccessory ?? transition?.current.isProducedByAccessory),
            transition?.changes.map(\.rawValue).joined(separator: "|") ?? "",
            transition?.text ?? "",
            line.deviceModel ?? "",
            line.machineIdentifier ?? "",
            line.systemName ?? "",
            line.systemVersion ?? "",
            line.message ?? ""
        ]
        return cells.map(csvField).joined(separator: ",")
    }

    public static func field(_ value: String) -> String {
        csvField(value)
    }
}

public final class SessionFileLog {
    public let jsonlURL: URL
    public let csvURL: URL
    public let header: SessionHeader
    private var jsonlHandle: FileHandle?
    private var csvHandle: FileHandle?
    private var closed = false

    public init(directory: URL, header: SessionHeader) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.header = header
        jsonlURL = directory.appendingPathComponent("\(header.sessionID).jsonl")
        csvURL = directory.appendingPathComponent("\(header.sessionID).csv")
        _ = FileManager.default.createFile(atPath: jsonlURL.path, contents: nil)
        _ = FileManager.default.createFile(atPath: csvURL.path, contents: nil)
        jsonlHandle = try FileHandle(forWritingTo: jsonlURL)
        csvHandle = try FileHandle(forWritingTo: csvURL)
        try writeCSV(SessionCSV.header + "\n")
        try write(SessionCodec.headerLine(header))
    }

    public func appendFix(_ sample: LocationSample) throws {
        try write(SessionCodec.fixLine(sessionID: header.sessionID, sample: sample, now: sample.receivedAt))
    }

    public func appendTransition(_ event: SourceTransitionEvent) throws {
        try write(SessionCodec.transitionLine(sessionID: header.sessionID, event: event))
    }

    public func appendError(_ message: String) throws {
        try write(SessionCodec.errorLine(sessionID: header.sessionID, message: message))
    }

    public func synchronize() {
        jsonlHandle?.synchronizeFile()
        csvHandle?.synchronizeFile()
    }

    public func close() {
        synchronize()
        jsonlHandle?.closeFile()
        csvHandle?.closeFile()
        jsonlHandle = nil
        csvHandle = nil
        closed = true
    }

    public func removeFiles() throws {
        close()
        if FileManager.default.fileExists(atPath: jsonlURL.path) {
            try FileManager.default.removeItem(at: jsonlURL)
        }
        if FileManager.default.fileExists(atPath: csvURL.path) {
            try FileManager.default.removeItem(at: csvURL)
        }
    }

    deinit {
        close()
    }

    private func write(_ line: SessionLine) throws {
        let text = try SessionCodec.encode(line)
        guard let data = text.data(using: .utf8) else { throw SessionLogError.unreadable }
        try writeJSONL(data)
        try writeCSV(SessionCSV.row(line) + "\n")
        synchronize()
    }

    private func writeJSONL(_ data: Data) throws {
        guard !closed, let jsonlHandle else { throw SessionLogError.closed }
        jsonlHandle.seekToEndOfFile()
        jsonlHandle.write(data)
    }

    private func writeCSV(_ text: String) throws {
        guard !closed, let csvHandle, let data = text.data(using: .utf8) else {
            throw SessionLogError.closed
        }
        csvHandle.seekToEndOfFile()
        csvHandle.write(data)
    }
}

private func csvTime(_ date: Date?) -> String {
    guard let date else { return "" }
    return LogDate.string(from: date)
}

private func csvNumber(_ value: Double?) -> String {
    guard let value else { return "" }
    guard value.isFinite else { return "nan" }
    return String(format: "%.8f", locale: Locale(identifier: "en_US_POSIX"), value)
}

private func csvFlag(_ value: Bool?) -> String {
    switch value {
    case nil:
        return ""
    case true?:
        return "true"
    case false?:
        return "false"
    }
}

private func sourceKind(_ source: SourceInformationState?) -> String {
    switch source {
    case nil:
        return ""
    case .absent:
        return "absent"
    case .present:
        return "present"
    }
}

private func csvField(_ value: String) -> String {
    if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    return value
}
