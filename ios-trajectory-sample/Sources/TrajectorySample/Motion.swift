import Foundation
import LocationLoggerCore

public struct SeededGenerator: Equatable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// [0, 1)。
    public mutating func unit() -> Double {
        let value = next() >> 11
        return Double(value) / 9_007_199_254_740_992
    }

    public mutating func uniform(_ range: ClosedRange<Double>) -> Double {
        let span = range.upperBound - range.lowerBound
        if span == 0 { return range.lowerBound }
        return range.lowerBound + span * unit()
    }
}

public struct SpeedSmoother: Equatable {
    public var alpha: Double
    private var value: Double?

    public init(alpha: Double) {
        self.alpha = alpha
    }

    public mutating func push(_ instant: Double) -> Double {
        guard let value else {
            self.value = instant
            return instant
        }
        let next = value + alpha * (instant - value)
        self.value = next
        return next
    }
}

public struct CourseLimiter: Equatable {
    public var maxDegreesPerSecond: Double
    private var course: Double?

    public init(maxDegreesPerSecond: Double) {
        self.maxDegreesPerSecond = maxDegreesPerSecond
    }

    /// 目标无效时返回 -1，但保留上一次有效方向，恢复运动后继续限速。
    public mutating func push(target: Double?, dt: TimeInterval) -> Double {
        guard let target, target.isFinite, target >= 0 else { return LocationValue.invalid }
        let wrapped = wrapCourse(target)
        guard let course else {
            self.course = wrapped
            return wrapped
        }
        let maxStep = max(0, maxDegreesPerSecond) * max(0, dt)
        let delta = signedCourseDelta(from: course, to: wrapped)
        let clamped = min(max(delta, -maxStep), maxStep)
        let next = wrapCourse(course + clamped)
        self.course = next
        return next
    }
}

struct StopAndGoSchedule: Equatable {
    var accelTime: Double
    var cruiseTime: Double
    var decelTime: Double
    var peak: Double
    var accelDistance: Double
    var cruiseDistance: Double
    var totalTime: Double
}

func stopAndGoSchedule(length: Double, cruise: Double, acceleration: Double) -> StopAndGoSchedule {
    guard length > 0, cruise > 0, acceleration > 0 else {
        return StopAndGoSchedule(
            accelTime: 0, cruiseTime: 0, decelTime: 0, peak: 0,
            accelDistance: 0, cruiseDistance: 0, totalTime: 0
        )
    }
    let accelDistance = cruise * cruise / (2 * acceleration)
    if 2 * accelDistance <= length {
        let accelTime = cruise / acceleration
        let cruiseDistance = length - 2 * accelDistance
        return StopAndGoSchedule(
            accelTime: accelTime,
            cruiseTime: cruiseDistance / cruise,
            decelTime: accelTime,
            peak: cruise,
            accelDistance: accelDistance,
            cruiseDistance: cruiseDistance,
            totalTime: accelTime * 2 + cruiseDistance / cruise
        )
    }
    let peak = sqrt(acceleration * length)
    let halfTime = peak / acceleration
    return StopAndGoSchedule(
        accelTime: halfTime,
        cruiseTime: 0,
        decelTime: halfTime,
        peak: peak,
        accelDistance: length / 2,
        cruiseDistance: 0,
        totalTime: halfTime * 2
    )
}

/// 单段梯形速度下，沿程距离。超过段末就停在段末。
public func stopAndGoDistance(time: TimeInterval, length: Double, cruise: Double, acceleration: Double) -> Double {
    if time <= 0 || length <= 0 { return 0 }
    let schedule = stopAndGoSchedule(length: length, cruise: cruise, acceleration: acceleration)
    if schedule.totalTime <= 0 { return min(max(length, 0), length) }
    let local = min(time, schedule.totalTime)
    let distance: Double
    if local <= schedule.accelTime {
        distance = 0.5 * acceleration * local * local
    } else if local <= schedule.accelTime + schedule.cruiseTime {
        let cruiseTime = local - schedule.accelTime
        distance = schedule.accelDistance + schedule.peak * cruiseTime
    } else {
        let decelTime = local - schedule.accelTime - schedule.cruiseTime
        distance = schedule.accelDistance + schedule.cruiseDistance + schedule.peak * decelTime - 0.5 * acceleration * decelTime * decelTime
    }
    return min(max(distance, 0), length)
}
