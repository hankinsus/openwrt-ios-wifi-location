import Foundation

/// 苹果把负的精度、速度、方向定义为无效。开发者模拟定位里常见的占位是 -1。
/// 日志保留这个原始数字。界面另走 `formatFix`，不把 -1 当成真实的米或米/秒。
public enum LocationValue {
    public static let invalid = -1.0

    public static func isNegativeSentinel(_ value: Double) -> Bool {
        value.isFinite && value < 0
    }
}

/// `sourceInformation` 缺失和「两个标记都是否」不是同一件事，分开记。
public enum SourceInformationState: Equatable {
    case absent
    case present(simulatedBySoftware: Bool, producedByAccessory: Bool)

    public var isSimulatedBySoftware: Bool? {
        switch self {
        case .absent:
            return nil
        case .present(let simulated, _):
            return simulated
        }
    }

    public var isProducedByAccessory: Bool? {
        switch self {
        case .absent:
            return nil
        case .present(_, let accessory):
            return accessory
        }
    }
}

extension SourceInformationState: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind
        case isSimulatedBySoftware
        case isProducedByAccessory
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .absent:
            try container.encode("absent", forKey: .kind)
        case .present(let simulated, let accessory):
            try container.encode("present", forKey: .kind)
            try container.encode(simulated, forKey: .isSimulatedBySoftware)
            try container.encode(accessory, forKey: .isProducedByAccessory)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        switch kind {
        case "absent":
            self = .absent
        case "present":
            let simulated = try container.decode(Bool.self, forKey: .isSimulatedBySoftware)
            let accessory = try container.decode(Bool.self, forKey: .isProducedByAccessory)
            self = .present(simulatedBySoftware: simulated, producedByAccessory: accessory)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .kind,
                in: container,
                debugDescription: "未知的 sourceInformation 种类：\(kind)"
            )
        }
    }
}

/// 一次定位回调的原始字段。数值保持系统给的原样，包括负的无效值。
public struct LocationSample: Equatable {
    public var latitude: Double
    public var longitude: Double
    public var horizontalAccuracy: Double
    public var verticalAccuracy: Double
    public var altitude: Double
    public var ellipsoidalAltitude: Double?
    public var speed: Double
    public var speedAccuracy: Double
    public var course: Double
    public var courseAccuracy: Double
    public var timestamp: Date
    public var floorLevel: Int?
    public var source: SourceInformationState
    public var receivedAt: Date

    public init(
        latitude: Double,
        longitude: Double,
        horizontalAccuracy: Double,
        verticalAccuracy: Double,
        altitude: Double,
        ellipsoidalAltitude: Double?,
        speed: Double,
        speedAccuracy: Double,
        course: Double,
        courseAccuracy: Double,
        timestamp: Date,
        floorLevel: Int?,
        source: SourceInformationState,
        receivedAt: Date
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.horizontalAccuracy = horizontalAccuracy
        self.verticalAccuracy = verticalAccuracy
        self.altitude = altitude
        self.ellipsoidalAltitude = ellipsoidalAltitude
        self.speed = speed
        self.speedAccuracy = speedAccuracy
        self.course = course
        self.courseAccuracy = courseAccuracy
        self.timestamp = timestamp
        self.floorLevel = floorLevel
        self.source = source
        self.receivedAt = receivedAt
    }
}

extension LocationSample: Codable {
    private enum CodingKeys: String, CodingKey {
        case latitude
        case longitude
        case horizontalAccuracy
        case verticalAccuracy
        case altitude
        case ellipsoidalAltitude
        case speed
        case speedAccuracy
        case course
        case courseAccuracy
        case timestamp
        case floorLevel
        case source
        case receivedAt
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(latitude, forKey: .latitude)
        try container.encode(longitude, forKey: .longitude)
        try container.encode(horizontalAccuracy, forKey: .horizontalAccuracy)
        try container.encode(verticalAccuracy, forKey: .verticalAccuracy)
        try container.encode(altitude, forKey: .altitude)
        try container.encodeIfPresent(ellipsoidalAltitude, forKey: .ellipsoidalAltitude)
        try container.encode(speed, forKey: .speed)
        try container.encode(speedAccuracy, forKey: .speedAccuracy)
        try container.encode(course, forKey: .course)
        try container.encode(courseAccuracy, forKey: .courseAccuracy)
        try container.encode(LogDate.string(from: timestamp), forKey: .timestamp)
        try container.encodeIfPresent(floorLevel, forKey: .floorLevel)
        try container.encode(source, forKey: .source)
        try container.encode(LogDate.string(from: receivedAt), forKey: .receivedAt)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        latitude = try container.decode(Double.self, forKey: .latitude)
        longitude = try container.decode(Double.self, forKey: .longitude)
        horizontalAccuracy = try container.decode(Double.self, forKey: .horizontalAccuracy)
        verticalAccuracy = try container.decode(Double.self, forKey: .verticalAccuracy)
        altitude = try container.decode(Double.self, forKey: .altitude)
        ellipsoidalAltitude = try container.decodeIfPresent(Double.self, forKey: .ellipsoidalAltitude)
        speed = try container.decode(Double.self, forKey: .speed)
        speedAccuracy = try container.decode(Double.self, forKey: .speedAccuracy)
        course = try container.decode(Double.self, forKey: .course)
        courseAccuracy = try container.decode(Double.self, forKey: .courseAccuracy)
        timestamp = try Self.decodeDate(container, key: .timestamp)
        floorLevel = try container.decodeIfPresent(Int.self, forKey: .floorLevel)
        source = try container.decode(SourceInformationState.self, forKey: .source)
        receivedAt = try Self.decodeDate(container, key: .receivedAt)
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
