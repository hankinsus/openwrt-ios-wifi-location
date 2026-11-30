import Foundation

public enum ScenarioKind: String, Equatable, Codable {
    case openSky
    case urbanCanyon
    case indoorWiFi
    case cellularOnly
}

public enum ScenarioBounds {
    public static let openSkyHorizontal = 3.0...6.0
    public static let openSkyVertical = 4.0...8.0
    public static let openSkySpeedAccuracy = 0.10...0.40
    public static let openSkyCourseAccuracy = 5.0...12.0
    public static let openSkyEllipsoidalBias = 31.0
    public static let openSkyFallbackElevation = 40.0
    public static let openSkyAltitudeNoise = 0.5

    public static let urbanHorizontal = 15.0...45.0
    public static let urbanVertical = 12.0...30.0
    public static let urbanSpeedAccuracy = 0.50...2.0
    public static let urbanCourseAccuracy = 15.0...45.0
    public static let urbanEllipsoidalBias = 28.0
    public static let urbanFallbackElevation = 40.0
    public static let urbanAltitudeNoise = 1.5

    public static let indoorHorizontal = 8.0...30.0
    public static let indoorEllipsoidalBias = 30.0
    public static let indoorFallbackElevation = 12.0
    public static let indoorAltitudeNoise = 0.3

    public static let cellularHorizontal = 300.0...1200.0
    public static let cellularEllipsoidalBias = 30.0
    public static let cellularFallbackElevation = 40.0
    public static let cellularAltitudeNoise = 1.0
}

enum MotionPolicy {
    case whenStationary
    case alwaysInvalid
}

struct ScenarioSpec {
    var horizontal: ClosedRange<Double>
    var vertical: ClosedRange<Double>?
    var speedAccuracy: ClosedRange<Double>?
    var courseAccuracy: ClosedRange<Double>?
    var motion: MotionPolicy
    var altitudeNoise: Double
    var ellipsoidalBias: Double
    var fallbackElevation: Double
    var positionNoiseScale: Double
}

func scenarioSpec(_ kind: ScenarioKind) -> ScenarioSpec {
    switch kind {
    case .openSky:
        return ScenarioSpec(
            horizontal: ScenarioBounds.openSkyHorizontal,
            vertical: ScenarioBounds.openSkyVertical,
            speedAccuracy: ScenarioBounds.openSkySpeedAccuracy,
            courseAccuracy: ScenarioBounds.openSkyCourseAccuracy,
            motion: .whenStationary,
            altitudeNoise: ScenarioBounds.openSkyAltitudeNoise,
            ellipsoidalBias: ScenarioBounds.openSkyEllipsoidalBias,
            fallbackElevation: ScenarioBounds.openSkyFallbackElevation,
            positionNoiseScale: 1
        )
    case .urbanCanyon:
        return ScenarioSpec(
            horizontal: ScenarioBounds.urbanHorizontal,
            vertical: ScenarioBounds.urbanVertical,
            speedAccuracy: ScenarioBounds.urbanSpeedAccuracy,
            courseAccuracy: ScenarioBounds.urbanCourseAccuracy,
            motion: .whenStationary,
            altitudeNoise: ScenarioBounds.urbanAltitudeNoise,
            ellipsoidalBias: ScenarioBounds.urbanEllipsoidalBias,
            fallbackElevation: ScenarioBounds.urbanFallbackElevation,
            positionNoiseScale: 1
        )
    case .indoorWiFi:
        return ScenarioSpec(
            horizontal: ScenarioBounds.indoorHorizontal,
            vertical: nil,
            speedAccuracy: nil,
            courseAccuracy: nil,
            motion: .alwaysInvalid,
            altitudeNoise: ScenarioBounds.indoorAltitudeNoise,
            ellipsoidalBias: ScenarioBounds.indoorEllipsoidalBias,
            fallbackElevation: ScenarioBounds.indoorFallbackElevation,
            positionNoiseScale: 1
        )
    case .cellularOnly:
        return ScenarioSpec(
            horizontal: ScenarioBounds.cellularHorizontal,
            vertical: nil,
            speedAccuracy: nil,
            courseAccuracy: nil,
            motion: .alwaysInvalid,
            altitudeNoise: ScenarioBounds.cellularAltitudeNoise,
            ellipsoidalBias: ScenarioBounds.cellularEllipsoidalBias,
            fallbackElevation: ScenarioBounds.cellularFallbackElevation,
            positionNoiseScale: 1
        )
    }
}
