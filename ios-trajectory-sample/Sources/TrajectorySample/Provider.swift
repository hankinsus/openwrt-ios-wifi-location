import Foundation
import LocationLoggerCore

/// 合成点和回放都只在调用方进程里产生 `AppFix`。
/// 这个模块没有 CLLocationManager，不会写入系统定位，也不会走开发者模拟通道。
public enum FixOrigin: String, Equatable, Codable {
    case synthetic
    case replay
}

public struct AppFix: Equatable {
    public var sample: LocationSample
    /// 谁造的这一帧。`.synthetic` / `.replay` 都不是系统定位服务。
    public var origin: FixOrigin
    /// 交给 `makeSampleCLLocation` 的软件模拟位。只存在于本进程。
    public var markedSimulated: Bool

    public init(sample: LocationSample, origin: FixOrigin, markedSimulated: Bool) {
        self.sample = sample
        self.origin = origin
        self.markedSimulated = markedSimulated
    }
}

public protocol LocationProvider: AnyObject {
    func start()
    func stop()
    func nextFix() -> AppFix?
}

public final class SyntheticLocationProvider: LocationProvider {
    private let fixes: [AppFix]
    private var index = 0
    private var started = false

    public init(request: TrajectoryRequest) throws {
        fixes = try generateTrajectory(request)
    }

    public func start() {
        started = true
        index = 0
    }

    public func stop() {
        started = false
    }

    public func nextFix() -> AppFix? {
        guard started, index < fixes.count else { return nil }
        let fix = fixes[index]
        index += 1
        return fix
    }
}

public enum ScenarioPreset: String, Equatable, Codable {
    case openSkyCruise
    case urbanStopAndGo
    case indoorWiFi
    case cellularOnly
    case dropoutAndJump
}

public func request(
    for preset: ScenarioPreset,
    seed: UInt64,
    startedAt: Date = Date(timeIntervalSince1970: 1_700_000_000)
) -> TrajectoryRequest {
    let origin = LatLon(latitude: 35, longitude: 139)
    switch preset {
    case .openSkyCruise:
        return TrajectoryRequest(
            waypoints: [waypoint(origin), waypoint(offsetENU(origin: origin, east: 0, north: 200))],
            cadence: 1,
            interpolation: .greatCircle,
            motion: .cruise(metersPerSecond: 10),
            scenario: .openSky,
            seed: seed,
            maxTurnRateDegreesPerSecond: 45,
            speedSmoothingAlpha: 0.4,
            startedAt: startedAt
        )
    case .urbanStopAndGo:
        let corner = offsetENU(origin: origin, east: 80, north: 0)
        let end = offsetENU(origin: origin, east: 80, north: 80)
        return TrajectoryRequest(
            waypoints: [
                waypoint(origin),
                Waypoint(latitude: corner.latitude, longitude: corner.longitude, elevation: 42, stop: true),
                Waypoint(latitude: end.latitude, longitude: end.longitude, elevation: 43, stop: true)
            ],
            cadence: 1,
            interpolation: .greatCircle,
            motion: .stopAndGo(cruise: 8, acceleration: 1.5, dwell: 4),
            scenario: .urbanCanyon,
            seed: seed,
            maxTurnRateDegreesPerSecond: 25,
            startedAt: startedAt
        )
    case .indoorWiFi:
        return TrajectoryRequest(
            waypoints: [waypoint(origin, elevation: 12), waypoint(offsetENU(origin: origin, east: 0, north: 30), elevation: 12)],
            cadence: 1,
            interpolation: .localENU,
            motion: .cruise(metersPerSecond: 1),
            scenario: .indoorWiFi,
            seed: seed,
            startedAt: startedAt,
            floorLevel: 1
        )
    case .cellularOnly:
        return TrajectoryRequest(
            waypoints: [waypoint(origin), waypoint(offsetENU(origin: origin, east: 500, north: 0))],
            cadence: 1,
            interpolation: .greatCircle,
            motion: .cruise(metersPerSecond: 12),
            scenario: .cellularOnly,
            seed: seed,
            startedAt: startedAt
        )
    case .dropoutAndJump:
        return TrajectoryRequest(
            waypoints: [waypoint(origin, elevation: 40), waypoint(offsetENU(origin: origin, east: 0, north: 200), elevation: 40)],
            cadence: 1,
            interpolation: .localENU,
            motion: .cruise(metersPerSecond: 10),
            scenario: .openSky,
            seed: seed,
            dropoutProbability: 0,
            dropoutTicks: [3, 4],
            jumpEvery: 6,
            jumpMeters: 50,
            maxTurnRateDegreesPerSecond: 360,
            speedSmoothingAlpha: 1,
            startedAt: startedAt,
            accuracyOverride: AccuracyOverride(
                horizontal: 5,
                vertical: 6,
                speedAccuracy: 0.2,
                courseAccuracy: 8,
                positionNoise: 0,
                altitudeNoise: 0
            )
        )
    }
}

public enum SampleBackend: Equatable {
    case synthetic(ScenarioPreset, seed: UInt64, markSimulated: Bool)
    case replay(jsonl: String, markSimulatedOverride: Bool?)
}

public func makeSampleProvider(_ backend: SampleBackend) throws -> LocationProvider {
    switch backend {
    case .synthetic(let preset, let seed, let markSimulated):
        var sampleRequest = request(for: preset, seed: seed)
        sampleRequest.markSimulated = markSimulated
        return try SyntheticLocationProvider(request: sampleRequest)
    case .replay(let jsonl, let override):
        return try ReplayLocationProvider(jsonl: jsonl, markSimulatedOverride: override)
    }
}

private func waypoint(_ point: LatLon, elevation: Double? = nil) -> Waypoint {
    Waypoint(latitude: point.latitude, longitude: point.longitude, elevation: elevation)
}
