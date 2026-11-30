import Foundation
import LocationLoggerCore

public struct Waypoint: Equatable {
    public var latitude: Double
    public var longitude: Double
    public var elevation: Double?
    public var timeOffset: TimeInterval?
    public var stop: Bool

    public init(
        latitude: Double,
        longitude: Double,
        elevation: Double? = nil,
        timeOffset: TimeInterval? = nil,
        stop: Bool = false
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.elevation = elevation
        self.timeOffset = timeOffset
        self.stop = stop
    }

    public var latLon: LatLon {
        LatLon(latitude: latitude, longitude: longitude)
    }
}

public enum MotionProfile: Equatable {
    case cruise(metersPerSecond: Double)
    case stopAndGo(cruise: Double, acceleration: Double, dwell: TimeInterval)
}

/// 有覆盖值时不再抽精度和位置噪声。室内 / 蜂窝场景仍然把垂直精度、速度、方向写成 -1。
public struct AccuracyOverride: Equatable {
    public var horizontal: Double
    public var vertical: Double
    public var speedAccuracy: Double
    public var courseAccuracy: Double
    public var positionNoise: Double
    public var altitudeNoise: Double

    public init(
        horizontal: Double,
        vertical: Double,
        speedAccuracy: Double,
        courseAccuracy: Double,
        positionNoise: Double,
        altitudeNoise: Double
    ) {
        self.horizontal = horizontal
        self.vertical = vertical
        self.speedAccuracy = speedAccuracy
        self.courseAccuracy = courseAccuracy
        self.positionNoise = positionNoise
        self.altitudeNoise = altitudeNoise
    }
}

public struct TrajectoryRequest: Equatable {
    public var waypoints: [Waypoint]
    public var cadence: TimeInterval
    public var interpolation: Interpolation
    public var motion: MotionProfile
    public var scenario: ScenarioKind
    public var seed: UInt64
    public var dropoutProbability: Double
    public var dropoutTicks: [Int]
    public var jumpEvery: Int?
    public var jumpMeters: Double
    public var maxTurnRateDegreesPerSecond: Double
    public var speedSmoothingAlpha: Double
    public var stationaryDistanceMeters: Double
    public var markSimulated: Bool
    public var startedAt: Date
    public var floorLevel: Int?
    public var accuracyOverride: AccuracyOverride?

    public init(
        waypoints: [Waypoint],
        cadence: TimeInterval = 1,
        interpolation: Interpolation = .greatCircle,
        motion: MotionProfile = .cruise(metersPerSecond: 10),
        scenario: ScenarioKind = .openSky,
        seed: UInt64 = 1,
        dropoutProbability: Double = 0,
        dropoutTicks: [Int] = [],
        jumpEvery: Int? = nil,
        jumpMeters: Double = 0,
        maxTurnRateDegreesPerSecond: Double = 45,
        speedSmoothingAlpha: Double = 0.4,
        stationaryDistanceMeters: Double = 0.8,
        markSimulated: Bool = true,
        startedAt: Date = Date(timeIntervalSince1970: 1_700_000_000),
        floorLevel: Int? = nil,
        accuracyOverride: AccuracyOverride? = nil
    ) {
        self.waypoints = waypoints
        self.cadence = cadence
        self.interpolation = interpolation
        self.motion = motion
        self.scenario = scenario
        self.seed = seed
        self.dropoutProbability = dropoutProbability
        self.dropoutTicks = dropoutTicks
        self.jumpEvery = jumpEvery
        self.jumpMeters = jumpMeters
        self.maxTurnRateDegreesPerSecond = maxTurnRateDegreesPerSecond
        self.speedSmoothingAlpha = speedSmoothingAlpha
        self.stationaryDistanceMeters = stationaryDistanceMeters
        self.markSimulated = markSimulated
        self.startedAt = startedAt
        self.floorLevel = floorLevel
        self.accuracyOverride = accuracyOverride
    }
}

public enum TrajectoryError: Error, Equatable {
    case needTwoWaypoints
    case coordinateOutOfRange
    case mixedTimeOffsets
    case nonIncreasingTime
    case invalidCadence
    case invalidMotion
    case tooManySamples
    case noFixes
}

struct PathSegment {
    var start: LatLon
    var end: LatLon
    var length: Double
    var startDistance: Double
    var startElevation: Double
    var endElevation: Double
    var dwell: TimeInterval
}

public func generateTrajectory(_ request: TrajectoryRequest) throws -> [AppFix] {
    let spec = scenarioSpec(request.scenario)
    let timed = try validate(request)
    let segments = try makeSegments(request, fallback: spec.fallbackElevation, timed: timed)
    let times = try sampleTimes(request, segments: segments, timed: timed)
    if times.count > 100_000 { throw TrajectoryError.tooManySamples }

    var rng = SeededGenerator(seed: request.seed)
    var smoother = SpeedSmoother(alpha: request.speedSmoothingAlpha)
    var limiter = CourseLimiter(maxDegreesPerSecond: request.maxTurnRateDegreesPerSecond)
    var previous: (time: Double, point: LatLon)?
    var fixes: [AppFix] = []

    for (tick, time) in times.enumerated() {
        let dropRoll = rng.unit()
        if request.dropoutTicks.contains(tick) || dropRoll < request.dropoutProbability {
            continue
        }
        let drawn = drawAccuracies(spec: spec, override: request.accuracyOverride, rng: &rng)
        let placed = place(distance: distance(at: time, request: request, segments: segments, timed: timed), segments: segments, method: request.interpolation)
        var point = placed.point
        if drawn.radius > 0 {
            point = offsetENU(origin: point, east: drawn.radius * sin(radians(drawn.bearing)), north: drawn.radius * cos(radians(drawn.bearing)))
        }
        if let every = request.jumpEvery, every > 0, tick > 0, tick % every == 0, request.jumpMeters > 0 {
            point = offsetENU(origin: point, east: request.jumpMeters, north: 0)
        }
        let motion = motionFields(
            policy: spec.motion,
            time: time,
            point: point,
            segmentCourse: placed.course,
            previous: previous,
            method: request.interpolation,
            stationary: request.stationaryDistanceMeters,
            speedAccuracy: drawn.speedAccuracy,
            courseAccuracy: drawn.courseAccuracy,
            smoother: &smoother,
            limiter: &limiter
        )
        let altitude = placed.elevation + drawn.altitudeNoise
        let timestamp = request.startedAt.addingTimeInterval(time)
        let sample = LocationSample(
            latitude: point.latitude,
            longitude: point.longitude,
            horizontalAccuracy: drawn.horizontal,
            verticalAccuracy: drawn.vertical,
            altitude: altitude,
            ellipsoidalAltitude: altitude + spec.ellipsoidalBias,
            speed: motion.speed,
            speedAccuracy: motion.speedAccuracy,
            course: motion.course,
            courseAccuracy: motion.courseAccuracy,
            timestamp: timestamp,
            floorLevel: request.floorLevel,
            source: .present(simulatedBySoftware: request.markSimulated, producedByAccessory: false),
            receivedAt: timestamp
        )
        fixes.append(AppFix(sample: sample, origin: .synthetic, markedSimulated: request.markSimulated))
        previous = (time, point)
    }
    if fixes.isEmpty { throw TrajectoryError.noFixes }
    return fixes
}

private struct DrawnAccuracy {
    var horizontal: Double
    var vertical: Double
    var speedAccuracy: Double
    var courseAccuracy: Double
    var bearing: Double
    var radius: Double
    var altitudeNoise: Double
}

private func drawAccuracies(spec: ScenarioSpec, override: AccuracyOverride?, rng: inout SeededGenerator) -> DrawnAccuracy {
    if let override {
        return DrawnAccuracy(
            horizontal: override.horizontal,
            vertical: spec.vertical == nil ? LocationValue.invalid : override.vertical,
            speedAccuracy: spec.speedAccuracy == nil ? LocationValue.invalid : override.speedAccuracy,
            courseAccuracy: spec.courseAccuracy == nil ? LocationValue.invalid : override.courseAccuracy,
            bearing: 0,
            radius: max(0, override.positionNoise),
            altitudeNoise: override.altitudeNoise
        )
    }
    let horizontal = rng.uniform(spec.horizontal)
    let vertical: Double
    if let range = spec.vertical {
        vertical = rng.uniform(range)
    } else {
        vertical = LocationValue.invalid
    }
    let speedAccuracy: Double
    if let range = spec.speedAccuracy {
        speedAccuracy = rng.uniform(range)
    } else {
        speedAccuracy = LocationValue.invalid
    }
    let courseAccuracy: Double
    if let range = spec.courseAccuracy {
        courseAccuracy = rng.uniform(range)
    } else {
        courseAccuracy = LocationValue.invalid
    }
    let bearing = rng.unit() * 360
    let radius = rng.unit() * horizontal * spec.positionNoiseScale
    let altitudeNoise = (rng.unit() * 2 - 1) * spec.altitudeNoise
    return DrawnAccuracy(
        horizontal: horizontal,
        vertical: vertical,
        speedAccuracy: speedAccuracy,
        courseAccuracy: courseAccuracy,
        bearing: bearing,
        radius: radius,
        altitudeNoise: altitudeNoise
    )
}

private struct MotionFields {
    var speed: Double
    var speedAccuracy: Double
    var course: Double
    var courseAccuracy: Double
}

private func motionFields(
    policy: MotionPolicy,
    time: Double,
    point: LatLon,
    segmentCourse: Double?,
    previous: (time: Double, point: LatLon)?,
    method: Interpolation,
    stationary: Double,
    speedAccuracy: Double,
    courseAccuracy: Double,
    smoother: inout SpeedSmoother,
    limiter: inout CourseLimiter
) -> MotionFields {
    if policy == .alwaysInvalid {
        return MotionFields(
            speed: LocationValue.invalid,
            speedAccuracy: LocationValue.invalid,
            course: LocationValue.invalid,
            courseAccuracy: LocationValue.invalid
        )
    }
    guard let previous else {
        return MotionFields(
            speed: LocationValue.invalid,
            speedAccuracy: LocationValue.invalid,
            course: limiter.push(target: segmentCourse, dt: 0),
            courseAccuracy: segmentCourse == nil ? LocationValue.invalid : courseAccuracy
        )
    }
    let dt = time - previous.time
    let step = pathDistance(from: previous.point, to: point, method: method)
    guard dt > 0, step >= stationary else {
        return MotionFields(
            speed: LocationValue.invalid,
            speedAccuracy: LocationValue.invalid,
            course: LocationValue.invalid,
            courseAccuracy: LocationValue.invalid
        )
    }
    let target = courseDegrees(from: previous.point, to: point)
    return MotionFields(
        speed: smoother.push(step / dt),
        speedAccuracy: speedAccuracy,
        course: limiter.push(target: target, dt: dt),
        courseAccuracy: target == nil ? LocationValue.invalid : courseAccuracy
    )
}

private func validate(_ request: TrajectoryRequest) throws -> Bool {
    guard request.waypoints.count >= 2 else { throw TrajectoryError.needTwoWaypoints }
    guard request.cadence >= 0.05, request.cadence.isFinite else { throw TrajectoryError.invalidCadence }
    guard request.dropoutProbability >= 0, request.dropoutProbability <= 1 else { throw TrajectoryError.invalidMotion }
    guard request.speedSmoothingAlpha >= 0, request.speedSmoothingAlpha <= 1 else { throw TrajectoryError.invalidMotion }
    guard request.jumpMeters >= 0 else { throw TrajectoryError.invalidMotion }
    for waypoint in request.waypoints {
        guard waypoint.latitude.isFinite, waypoint.longitude.isFinite,
              waypoint.latitude >= -90, waypoint.latitude <= 90,
              waypoint.longitude >= -180, waypoint.longitude <= 180 else {
            throw TrajectoryError.coordinateOutOfRange
        }
    }
    let timedCount = request.waypoints.filter { $0.timeOffset != nil }.count
    if timedCount != 0 && timedCount != request.waypoints.count {
        throw TrajectoryError.mixedTimeOffsets
    }
    if timedCount == request.waypoints.count {
        var last = -Double.infinity
        for waypoint in request.waypoints {
            let time = waypoint.timeOffset ?? 0
            if !(time > last) { throw TrajectoryError.nonIncreasingTime }
            last = time
        }
        return true
    }
    switch request.motion {
    case .cruise(let speed):
        if !(speed > 0) { throw TrajectoryError.invalidMotion }
    case .stopAndGo(let cruise, let acceleration, let dwell):
        if !(cruise > 0) || !(acceleration > 0) || dwell < 0 { throw TrajectoryError.invalidMotion }
    }
    return false
}

private func makeSegments(_ request: TrajectoryRequest, fallback: Double, timed: Bool) throws -> [PathSegment] {
    var segments: [PathSegment] = []
    var distance = 0.0
    for index in 0..<(request.waypoints.count - 1) {
        let start = request.waypoints[index]
        let end = request.waypoints[index + 1]
        let length = pathDistance(from: start.latLon, to: end.latLon, method: request.interpolation)
        let dwell: TimeInterval
        if timed {
            dwell = 0
        } else if case .stopAndGo(_, _, let dwellSeconds) = request.motion, end.stop {
            dwell = dwellSeconds
        } else {
            dwell = 0
        }
        segments.append(PathSegment(
            start: start.latLon,
            end: end.latLon,
            length: length,
            startDistance: distance,
            startElevation: start.elevation ?? fallback,
            endElevation: end.elevation ?? fallback,
            dwell: dwell
        ))
        distance += length
    }
    if !timed, case .cruise = request.motion, distance < 0.05 {
        throw TrajectoryError.invalidMotion
    }
    return segments
}

private func sampleTimes(_ request: TrajectoryRequest, segments: [PathSegment], timed: Bool) throws -> [Double] {
    let start: Double
    let end: Double
    if timed {
        start = request.waypoints[0].timeOffset ?? 0
        end = request.waypoints[request.waypoints.count - 1].timeOffset ?? start
    } else {
        start = 0
        end = duration(of: segments, motion: request.motion)
    }
    if !end.isFinite || end < start { throw TrajectoryError.invalidMotion }
    var times: [Double] = []
    var time = start
    while time < end - 1e-8 {
        times.append(time)
        time += request.cadence
    }
    times.append(end)
    return times
}

private func duration(of segments: [PathSegment], motion: MotionProfile) -> Double {
    switch motion {
    case .cruise(let speed):
        let length = (segments.last?.startDistance ?? 0) + (segments.last?.length ?? 0)
        return length / speed
    case .stopAndGo(let cruise, let acceleration, _):
        return segments.reduce(0) { partial, segment in
            partial + stopAndGoSchedule(length: segment.length, cruise: cruise, acceleration: acceleration).totalTime + segment.dwell
        }
    }
}

private func distance(at time: Double, request: TrajectoryRequest, segments: [PathSegment], timed: Bool) -> Double {
    if timed {
        return timedDistance(at: time, waypoints: request.waypoints, segments: segments)
    }
    switch request.motion {
    case .cruise(let speed):
        let total = (segments.last?.startDistance ?? 0) + (segments.last?.length ?? 0)
        return min(total, max(0, speed * time))
    case .stopAndGo(let cruise, let acceleration, _):
        var cursor = 0.0
        for segment in segments {
            let schedule = stopAndGoSchedule(length: segment.length, cruise: cruise, acceleration: acceleration)
            let moveEnd = cursor + schedule.totalTime
            if time <= moveEnd + 1e-9 {
                let local = min(schedule.totalTime, max(0, time - cursor))
                return segment.startDistance + stopAndGoDistance(
                    time: local,
                    length: segment.length,
                    cruise: cruise,
                    acceleration: acceleration
                )
            }
            cursor = moveEnd
            let dwellEnd = cursor + segment.dwell
            if time <= dwellEnd + 1e-9 {
                return segment.startDistance + segment.length
            }
            cursor = dwellEnd
        }
        return (segments.last?.startDistance ?? 0) + (segments.last?.length ?? 0)
    }
}

private func timedDistance(at time: Double, waypoints: [Waypoint], segments: [PathSegment]) -> Double {
    for (index, segment) in segments.enumerated() {
        let startTime = waypoints[index].timeOffset ?? 0
        let endTime = waypoints[index + 1].timeOffset ?? startTime
        let isLast = index == segments.count - 1
        if time <= endTime + 1e-9 || isLast {
            let span = endTime - startTime
            let fraction = span <= 0 ? 1 : min(1, max(0, (time - startTime) / span))
            return segment.startDistance + segment.length * fraction
        }
    }
    return 0
}

private struct PlacedPoint {
    var point: LatLon
    var course: Double?
    var elevation: Double
}

private func place(distance: Double, segments: [PathSegment], method: Interpolation) -> PlacedPoint {
    guard let first = segments.first else {
        return PlacedPoint(point: LatLon(latitude: 0, longitude: 0), course: nil, elevation: 0)
    }
    for (index, segment) in segments.enumerated() {
        let end = segment.startDistance + segment.length
        let isLast = index == segments.count - 1
        if distance < end - 1e-6 || isLast {
            let fraction: Double
            if segment.length <= 1e-8 {
                fraction = 1
            } else {
                fraction = min(1, max(0, (distance - segment.startDistance) / segment.length))
            }
            let point = interpolate(from: segment.start, to: segment.end, fraction: fraction, method: method)
            let elevation = segment.startElevation + (segment.endElevation - segment.startElevation) * fraction
            return PlacedPoint(
                point: point,
                course: courseDegrees(from: segment.start, to: segment.end),
                elevation: elevation
            )
        }
    }
    return PlacedPoint(point: first.start, course: nil, elevation: first.startElevation)
}
