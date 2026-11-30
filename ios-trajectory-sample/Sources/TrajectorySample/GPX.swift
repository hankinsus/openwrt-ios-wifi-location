import Foundation
import LocationLoggerCore

public enum GPXError: Error, Equatable {
    case malformed
    case noTrackPoints
    case mixedTimes
}

/// 只认识 `<trkpt lat lon>`，以及里面的 `<ele>` 和 `<time>`。
/// 不解析扩展、航点 `<wpt>` 或命名空间。时间用 UTC 的 `Z` 结尾。
public func waypoints(fromGPX xml: String) throws -> [Waypoint] {
    var points: [GPXPoint] = []
    var rest = xml[...]
    while let tag = rest.range(of: "<trkpt") {
        let afterName = rest[tag.upperBound...]
        guard let endOfOpen = afterName.firstIndex(of: ">") else { throw GPXError.malformed }
        let header = afterName[..<endOfOpen]
        let selfClosing = header.last == "/"
        let body: Substring
        let next: String.Index
        if selfClosing {
            body = ""
            next = afterName.index(after: endOfOpen)
        } else {
            guard let close = afterName.range(of: "</trkpt>") else { throw GPXError.malformed }
            body = afterName[afterName.index(after: endOfOpen)..<close.lowerBound]
            next = close.upperBound
        }
        guard let latitude = attribute("lat", in: header).flatMap(Double.init),
              let longitude = attribute("lon", in: header).flatMap(Double.init) else {
            throw GPXError.malformed
        }
        let elevation = elementText("ele", in: body).flatMap(Double.init)
        let time: Date?
        if let rawTime = elementText("time", in: body) {
            guard let parsed = LogDate.date(from: rawTime) else { throw GPXError.malformed }
            time = parsed
        } else {
            time = nil
        }
        points.append(GPXPoint(latitude: latitude, longitude: longitude, elevation: elevation, time: time))
        rest = rest[next...]
    }
    if points.isEmpty { throw GPXError.noTrackPoints }
    let dated = points.compactMap(\.time)
    if dated.isEmpty {
        return points.map {
            Waypoint(latitude: $0.latitude, longitude: $0.longitude, elevation: $0.elevation)
        }
    }
    if dated.count != points.count { throw GPXError.mixedTimes }
    let first = dated[0]
    return points.map { point in
        Waypoint(
            latitude: point.latitude,
            longitude: point.longitude,
            elevation: point.elevation,
            timeOffset: (point.time ?? first).timeIntervalSince(first)
        )
    }
}

private struct GPXPoint {
    var latitude: Double
    var longitude: Double
    var elevation: Double?
    var time: Date?
}

private func attribute(_ name: String, in header: Substring) -> String? {
    for quote: Character in ["\"", "'"] {
        let needle = "\(name)=\(quote)"
        guard let found = header.range(of: needle) else { continue }
        let value = header[found.upperBound...]
        guard let end = value.firstIndex(of: quote) else { return nil }
        return String(value[..<end])
    }
    return nil
}

private func elementText(_ name: String, in body: Substring) -> String? {
    guard let open = body.range(of: "<\(name)>"),
          let close = body.range(of: "</\(name)>"),
          open.upperBound <= close.lowerBound else { return nil }
    return body[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
}
