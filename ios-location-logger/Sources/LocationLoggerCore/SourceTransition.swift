import Foundation

public enum SourceChange: String, Equatable, Codable {
    case initial
    case sourceBecamePresent
    case sourceBecameAbsent
    case simulatedBySoftwareChanged
    case producedByAccessoryChanged
}

public struct SourceTransitionEvent: Equatable {
    public var locationTimestamp: Date
    public var receivedAt: Date
    public var previous: SourceInformationState?
    public var current: SourceInformationState
    public var changes: [SourceChange]
    public var text: String

    public init(
        locationTimestamp: Date,
        receivedAt: Date,
        previous: SourceInformationState?,
        current: SourceInformationState,
        changes: [SourceChange],
        text: String
    ) {
        self.locationTimestamp = locationTimestamp
        self.receivedAt = receivedAt
        self.previous = previous
        self.current = current
        self.changes = changes
        self.text = text
    }
}

extension SourceTransitionEvent: Codable {
    private enum CodingKeys: String, CodingKey {
        case locationTimestamp
        case receivedAt
        case previous
        case current
        case changes
        case text
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(LogDate.string(from: locationTimestamp), forKey: .locationTimestamp)
        try container.encode(LogDate.string(from: receivedAt), forKey: .receivedAt)
        try container.encodeIfPresent(previous, forKey: .previous)
        try container.encode(current, forKey: .current)
        try container.encode(changes, forKey: .changes)
        try container.encode(text, forKey: .text)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        locationTimestamp = try Self.decodeDate(container, key: .locationTimestamp)
        receivedAt = try Self.decodeDate(container, key: .receivedAt)
        previous = try container.decodeIfPresent(SourceInformationState.self, forKey: .previous)
        current = try container.decode(SourceInformationState.self, forKey: .current)
        changes = try container.decode([SourceChange].self, forKey: .changes)
        text = try container.decode(String.self, forKey: .text)
    }

    private static func decodeDate(
        _ container: KeyedDecodingContainer<CodingKeys>,
        key: CodingKeys
    ) throws -> Date {
        let text = try container.decode(String.self, forKey: key)
        guard let date = LogDate.date(from: text) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "无法解析时间：\(text)")
        }
        return date
    }
}

public struct TransitionDetector {
    private var hasObservation = false
    private var previous = SourceInformationState.absent

    public init() {}

    /// 第一条样本记为「初始」，之后只有来源真的变了才返回事件。
    /// 不改 sample.source。模拟打开、清除、再关闭，会各自留下带时间的一条。
    public mutating func observe(_ sample: LocationSample) -> SourceTransitionEvent? {
        if !hasObservation {
            hasObservation = true
            previous = sample.source
            return SourceTransitionEvent(
                locationTimestamp: sample.timestamp,
                receivedAt: sample.receivedAt,
                previous: nil,
                current: sample.source,
                changes: [.initial],
                text: "初始：" + sourcePhrase(sample.source)
            )
        }
        let changes = sourceChanges(from: previous, to: sample.source)
        guard !changes.isEmpty else { return nil }
        let event = SourceTransitionEvent(
            locationTimestamp: sample.timestamp,
            receivedAt: sample.receivedAt,
            previous: previous,
            current: sample.source,
            changes: changes,
            text: describeSourceChange(from: previous, to: sample.source, changes: changes)
        )
        previous = sample.source
        return event
    }
}

func sourceChanges(from previous: SourceInformationState, to current: SourceInformationState) -> [SourceChange] {
    if previous == current { return [] }
    var changes: [SourceChange] = []
    switch (previous, current) {
    case (.absent, .present):
        changes.append(.sourceBecamePresent)
    case (.present, .absent):
        changes.append(.sourceBecameAbsent)
    default:
        break
    }
    if case .present(let oldSimulated, let oldAccessory) = previous,
       case .present(let newSimulated, let newAccessory) = current {
        if oldSimulated != newSimulated {
            changes.append(.simulatedBySoftwareChanged)
        }
        if oldAccessory != newAccessory {
            changes.append(.producedByAccessoryChanged)
        }
    }
    return changes
}

func describeSourceChange(
    from previous: SourceInformationState,
    to current: SourceInformationState,
    changes: [SourceChange]
) -> String {
    var parts: [String] = []
    if changes.contains(.sourceBecameAbsent) {
        parts.append("sourceInformation 变为未提供（之前：\(sourcePhrase(previous))）")
    }
    if changes.contains(.sourceBecamePresent) {
        parts.append("sourceInformation 出现（\(sourcePhrase(current))）")
    }
    if changes.contains(.simulatedBySoftwareChanged) {
        parts.append("软件模拟 \(flagWord(previous.isSimulatedBySoftware)) → \(flagWord(current.isSimulatedBySoftware))")
    }
    if changes.contains(.producedByAccessoryChanged) {
        parts.append("外设产生 \(flagWord(previous.isProducedByAccessory)) → \(flagWord(current.isProducedByAccessory))")
    }
    if parts.isEmpty {
        return "来源变化：\(sourcePhrase(previous)) → \(sourcePhrase(current))"
    }
    return parts.joined(separator: "；")
}

private func sourcePhrase(_ source: SourceInformationState) -> String {
    switch source {
    case .absent:
        return "sourceInformation 未提供"
    case .present(let simulated, let accessory):
        return "软件模拟 \(flagWord(simulated))，外设产生 \(flagWord(accessory))"
    }
}

private func flagWord(_ value: Bool?) -> String {
    switch value {
    case nil:
        return "未提供"
    case true?:
        return "是"
    case false?:
        return "否"
    }
}
