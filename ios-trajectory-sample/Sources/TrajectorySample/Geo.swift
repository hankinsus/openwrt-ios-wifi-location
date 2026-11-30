import Foundation

public struct LatLon: Equatable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

public enum Earth {
    /// WGS84 长半轴，单位米。这里用它算局部距离，不做地形改正。
    public static let radiusMeters = 6_378_137.0
}

public enum Interpolation: String, Equatable, Codable {
    case greatCircle
    case localENU
}

public func distanceMeters(from start: LatLon, to end: LatLon) -> Double {
    Earth.radiusMeters * centralAngleRadians(from: start, to: end)
}

public func centralAngleRadians(from start: LatLon, to end: LatLon) -> Double {
    let φ1 = radians(start.latitude)
    let φ2 = radians(end.latitude)
    let Δφ = radians(end.latitude - start.latitude)
    let Δλ = radians(end.longitude - start.longitude)
    let sinΔφ = sin(Δφ / 2)
    let sinΔλ = sin(Δλ / 2)
    let h = sinΔφ * sinΔφ + cos(φ1) * cos(φ2) * sinΔλ * sinΔλ
    return 2 * asin(min(1, sqrt(max(0, h))))
}

/// 从起点看终点的方位角，0 度是北，顺时针。两点几乎重合时返回 nil。
public func courseDegrees(from start: LatLon, to end: LatLon) -> Double? {
    if distanceMeters(from: start, to: end) < 0.01 { return nil }
    let φ1 = radians(start.latitude)
    let φ2 = radians(end.latitude)
    let Δλ = radians(end.longitude - start.longitude)
    let y = sin(Δλ) * cos(φ2)
    let x = cos(φ1) * sin(φ2) - sin(φ1) * cos(φ2) * cos(Δλ)
    return wrapCourse(degrees(atan2(y, x)))
}

public func interpolateGreatCircle(from start: LatLon, to end: LatLon, fraction: Double) -> LatLon {
    let fraction = min(1, max(0, fraction))
    let δ = centralAngleRadians(from: start, to: end)
    if δ < 1e-12 { return start }
    let φ1 = radians(start.latitude)
    let λ1 = radians(start.longitude)
    let φ2 = radians(end.latitude)
    let λ2 = radians(end.longitude)
    let a = sin((1 - fraction) * δ) / sin(δ)
    let b = sin(fraction * δ) / sin(δ)
    let x = a * cos(φ1) * cos(λ1) + b * cos(φ2) * cos(λ2)
    let y = a * cos(φ1) * sin(λ1) + b * cos(φ2) * sin(λ2)
    let z = a * sin(φ1) + b * sin(φ2)
    let φ = atan2(z, sqrt(x * x + y * y))
    let λ = atan2(y, x)
    return LatLon(latitude: degrees(φ), longitude: degrees(λ))
}

public func enuOffset(from origin: LatLon, to point: LatLon) -> (east: Double, north: Double) {
    let φ = radians(origin.latitude)
    let north = radians(point.latitude - origin.latitude) * Earth.radiusMeters
    let east = radians(point.longitude - origin.longitude) * Earth.radiusMeters * cos(φ)
    return (east, north)
}

public func offsetENU(origin: LatLon, east: Double, north: Double) -> LatLon {
    let φ = radians(origin.latitude)
    let latitude = origin.latitude + degrees(north / Earth.radiusMeters)
    let cosine = cos(φ)
    let longitude: Double
    if abs(cosine) < 1e-8 {
        longitude = origin.longitude
    } else {
        longitude = origin.longitude + degrees(east / (Earth.radiusMeters * cosine))
    }
    return LatLon(latitude: latitude, longitude: longitude)
}

public func interpolateLocalENU(from start: LatLon, to end: LatLon, fraction: Double) -> LatLon {
    let fraction = min(1, max(0, fraction))
    let offset = enuOffset(from: start, to: end)
    return offsetENU(origin: start, east: offset.east * fraction, north: offset.north * fraction)
}

public func interpolate(from start: LatLon, to end: LatLon, fraction: Double, method: Interpolation) -> LatLon {
    switch method {
    case .greatCircle:
        return interpolateGreatCircle(from: start, to: end, fraction: fraction)
    case .localENU:
        return interpolateLocalENU(from: start, to: end, fraction: fraction)
    }
}

public func pathDistance(from start: LatLon, to end: LatLon, method: Interpolation) -> Double {
    switch method {
    case .greatCircle:
        return distanceMeters(from: start, to: end)
    case .localENU:
        let offset = enuOffset(from: start, to: end)
        return hypot(offset.east, offset.north)
    }
}

public func wrapCourse(_ degrees: Double) -> Double {
    guard degrees.isFinite else { return 0 }
    var value = degrees.truncatingRemainder(dividingBy: 360)
    if value < 0 { value += 360 }
    return value
}

public func signedCourseDelta(from start: Double, to end: Double) -> Double {
    var delta = wrapCourse(end) - wrapCourse(start)
    if delta > 180 { delta -= 360 }
    if delta < -180 { delta += 360 }
    return delta
}

public func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
public func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
