import Foundation
import XCTest
@testable import TrajectorySample

final class GeoTests: XCTestCase {
    func testLatitudeDegreeAndEastCourse() {
        let equator = distanceMeters(from: LatLon(latitude: 0, longitude: 0), to: LatLon(latitude: 1, longitude: 0))
        XCTAssertEqual(equator, 111_319.49079327357, accuracy: 0.01)
        XCTAssertEqual(courseDegrees(from: LatLon(latitude: 0, longitude: 0), to: LatLon(latitude: 1, longitude: 0))!, 0, accuracy: 1e-6)
        XCTAssertEqual(courseDegrees(from: LatLon(latitude: 0, longitude: 0), to: LatLon(latitude: 0, longitude: 1))!, 90, accuracy: 1e-6)
        XCTAssertNil(courseDegrees(from: LatLon(latitude: 1, longitude: 2), to: LatLon(latitude: 1, longitude: 2)))
    }

    func testGreatCircleMidpointOnEquator() {
        let mid = interpolateGreatCircle(
            from: LatLon(latitude: 0, longitude: 0),
            to: LatLon(latitude: 0, longitude: 2),
            fraction: 0.5
        )
        XCTAssertEqual(mid.latitude, 0, accuracy: 1e-9)
        XCTAssertEqual(mid.longitude, 1, accuracy: 1e-9)
    }

    func testLocalENUAgreesWithAShortNorthOffset() {
        let moved = offsetENU(origin: LatLon(latitude: 0, longitude: 0), east: 0, north: 100)
        XCTAssertEqual(moved.latitude, 0.0008983152841195215, accuracy: 1e-12)
        XCTAssertEqual(moved.longitude, 0, accuracy: 1e-12)
        let back = enuOffset(from: LatLon(latitude: 0, longitude: 0), to: moved)
        XCTAssertEqual(back.east, 0, accuracy: 1e-6)
        XCTAssertEqual(back.north, 100, accuracy: 1e-6)
        let mid = interpolateLocalENU(from: LatLon(latitude: 0, longitude: 0), to: moved, fraction: 0.5)
        XCTAssertEqual(mid.latitude, moved.latitude / 2, accuracy: 1e-12)
    }

    func testStopAndGoTrapezoid() {
        XCTAssertEqual(stopAndGoDistance(time: 0, length: 100, cruise: 10, acceleration: 2), 0)
        XCTAssertEqual(stopAndGoDistance(time: 2.5, length: 100, cruise: 10, acceleration: 2), 6.25, accuracy: 1e-9)
        XCTAssertEqual(stopAndGoDistance(time: 5, length: 100, cruise: 10, acceleration: 2), 25, accuracy: 1e-9)
        XCTAssertEqual(stopAndGoDistance(time: 10, length: 100, cruise: 10, acceleration: 2), 75, accuracy: 1e-9)
        XCTAssertEqual(stopAndGoDistance(time: 12.5, length: 100, cruise: 10, acceleration: 2), 93.75, accuracy: 1e-9)
        XCTAssertEqual(stopAndGoDistance(time: 15, length: 100, cruise: 10, acceleration: 2), 100, accuracy: 1e-9)
        XCTAssertEqual(stopAndGoDistance(time: 16, length: 100, cruise: 10, acceleration: 2), 100, accuracy: 1e-9)
    }

    func testCourseLimiterAndSmoother() {
        var limiter = CourseLimiter(maxDegreesPerSecond: 15)
        XCTAssertEqual(limiter.push(target: 90, dt: 1), 90)
        XCTAssertEqual(limiter.push(target: 0, dt: 1), 75)
        XCTAssertEqual(limiter.push(target: 0, dt: 1), 60)
        XCTAssertEqual(limiter.push(target: nil, dt: 1), -1)
        XCTAssertEqual(limiter.push(target: 0, dt: 1), 45)

        var smoother = SpeedSmoother(alpha: 0.5)
        XCTAssertEqual(smoother.push(0), 0)
        XCTAssertEqual(smoother.push(10), 5)
    }

    func testSeedRepeats() {
        var first = SeededGenerator(seed: 11)
        var second = SeededGenerator(seed: 11)
        var other = SeededGenerator(seed: 12)
        let a = (0..<5).map { _ in first.unit() }
        let b = (0..<5).map { _ in second.unit() }
        let c = (0..<5).map { _ in other.unit() }
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }
}

final class GeneratorTests: XCTestCase {
    func testCruiseSpeedAndFirstSampleUnknown() throws {
        let fixes = try generateTrajectory(northRequest(meters: 100))
        XCTAssertEqual(fixes.first?.sample.speed, -1)
        XCTAssertEqual(fixes[1].sample.speed, 10, accuracy: 0.05)
        XCTAssertEqual(fixes[1].sample.course, 0, accuracy: 0.05)
        XCTAssertEqual(fixes.last!.sample.latitude, northPoint(meters: 100).latitude, accuracy: 1e-8)
        XCTAssertEqual(fixes[1].sample.ellipsoidalAltitude! - fixes[1].sample.altitude, ScenarioBounds.openSkyEllipsoidalBias, accuracy: 1e-9)
        XCTAssertEqual(fixes[1].origin, .synthetic)
        XCTAssertTrue(fixes[1].markedSimulated)
        XCTAssertEqual(fixes[1].sample.source, .present(simulatedBySoftware: true, producedByAccessory: false))
    }

    func testTurnRateLimit() throws {
        let corner = offsetENU(origin: LatLon(latitude: 0, longitude: 0), east: 30, north: 0)
        let end = offsetENU(origin: corner, east: 0, north: 30)
        var request = northRequest(meters: 30)
        request.waypoints = [
            Waypoint(latitude: 0, longitude: 0, elevation: 40),
            Waypoint(latitude: corner.latitude, longitude: corner.longitude, elevation: 40),
            Waypoint(latitude: end.latitude, longitude: end.longitude, elevation: 40)
        ]
        request.maxTurnRateDegreesPerSecond = 15
        let fixes = try generateTrajectory(request)
        var previous: Double?
        var sawEast = false
        var sawTurned = false
        for fix in fixes {
            let course = fix.sample.course
            if course < 0 { continue }
            if course > 80 { sawEast = true }
            if course < 50 { sawTurned = true }
            if let previous {
                XCTAssertLessThanOrEqual(abs(signedCourseDelta(from: previous, to: course)), 15.001)
            }
            previous = course
        }
        XCTAssertTrue(sawEast)
        XCTAssertTrue(sawTurned)
    }

    func testStopAndGoEndsStationary() throws {
        var request = northRequest(meters: 100)
        request.motion = .stopAndGo(cruise: 10, acceleration: 2, dwell: 3)
        request.waypoints[1].stop = true
        let fixes = try generateTrajectory(request)
        XCTAssertTrue(fixes.contains { abs($0.sample.speed - 10) < 0.2 })
        XCTAssertEqual(fixes.last?.sample.speed, -1)
        XCTAssertEqual(fixes.last?.sample.course, -1)
        let end = northPoint(meters: 100)
        XCTAssertEqual(fixes.last!.sample.latitude, end.latitude, accuracy: 1e-7)
    }

    func testTimeOffsetsIgnoreCruiseSpeed() throws {
        var request = northRequest(meters: 100)
        request.motion = .cruise(metersPerSecond: 99)
        request.waypoints[0].timeOffset = 0
        request.waypoints[1].timeOffset = 10
        let fixes = try generateTrajectory(request)
        let midpoint = try XCTUnwrap(fixes.first { $0.sample.timestamp == request.startedAt.addingTimeInterval(5) })
        let halfway = northPoint(meters: 50)
        XCTAssertEqual(midpoint.sample.latitude, halfway.latitude, accuracy: 1e-7)
        XCTAssertEqual(midpoint.sample.speed, 10, accuracy: 0.05)
    }

    func testJumpAndDropout() throws {
        let jumped = try generateTrajectory(jumpRequest(jump: true, drop: false))
        let plain = try generateTrajectory(jumpRequest(jump: false, drop: false))
        XCTAssertEqual(jumped.count, plain.count)
        for index in jumped.indices where index % 6 != 0 || index == 0 {
            XCTAssertEqual(jumped[index].sample.latitude, plain[index].sample.latitude, accuracy: 1e-9)
            XCTAssertEqual(jumped[index].sample.longitude, plain[index].sample.longitude, accuracy: 1e-9)
        }
        let offset = pathDistance(
            from: LatLon(latitude: plain[6].sample.latitude, longitude: plain[6].sample.longitude),
            to: LatLon(latitude: jumped[6].sample.latitude, longitude: jumped[6].sample.longitude),
            method: .localENU
        )
        XCTAssertEqual(offset, 50, accuracy: 0.01)
        XCTAssertGreaterThan(jumped[6].sample.speed, 20)

        let dropped = try generateTrajectory(jumpRequest(jump: false, drop: true))
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let stamps = dropped.map(\.sample.timestamp)
        XCTAssertFalse(stamps.contains(start.addingTimeInterval(3)))
        XCTAssertFalse(stamps.contains(start.addingTimeInterval(4)))
        XCTAssertTrue(stamps.contains(start.addingTimeInterval(2)))
        XCTAssertTrue(stamps.contains(start.addingTimeInterval(5)))
        let afterGap = try XCTUnwrap(dropped.first { $0.sample.timestamp == start.addingTimeInterval(5) })
        XCTAssertEqual(afterGap.sample.speed, 10, accuracy: 0.05)
        XCTAssertEqual(dropped.count, 19)
    }

    func testIndoorAndCellularEmitInvalidMotion() throws {
        let indoor = try generateTrajectory(request(for: .indoorWiFi, seed: 3))
        for fix in indoor {
            XCTAssertEqual(fix.sample.speed, -1)
            XCTAssertEqual(fix.sample.course, -1)
            XCTAssertEqual(fix.sample.verticalAccuracy, -1)
            XCTAssertEqual(fix.sample.floorLevel, 1)
            XCTAssertGreaterThanOrEqual(fix.sample.horizontalAccuracy, ScenarioBounds.indoorHorizontal.lowerBound)
            XCTAssertLessThanOrEqual(fix.sample.horizontalAccuracy, ScenarioBounds.indoorHorizontal.upperBound)
            XCTAssertEqual(fix.sample.ellipsoidalAltitude! - fix.sample.altitude, ScenarioBounds.indoorEllipsoidalBias, accuracy: 1e-9)
        }
        let cellular = try generateTrajectory(request(for: .cellularOnly, seed: 3))
        XCTAssertTrue(cellular.allSatisfy { $0.sample.verticalAccuracy == -1 && $0.sample.speed == -1 })
        XCTAssertTrue(cellular.allSatisfy { $0.sample.horizontalAccuracy >= ScenarioBounds.cellularHorizontal.lowerBound })
    }

    func testSameSeedRepeatsAndMarkDoesNotMoveThePoint() throws {
        let first = try generateTrajectory(request(for: .openSkyCruise, seed: 7))
        let second = try generateTrajectory(request(for: .openSkyCruise, seed: 7))
        XCTAssertEqual(first, second)
        var quiet = request(for: .openSkyCruise, seed: 7)
        quiet.markSimulated = false
        let unmarked = try generateTrajectory(quiet)
        XCTAssertEqual(unmarked.map(\.sample.latitude), first.map(\.sample.latitude))
        XCTAssertFalse(unmarked[0].markedSimulated)
        XCTAssertEqual(unmarked[0].sample.source.isSimulatedBySoftware, false)
        let other = try generateTrajectory(request(for: .openSkyCruise, seed: 8))
        XCTAssertNotEqual(first, other)
    }

    func testPresetsAndRejections() throws {
        for preset in [ScenarioPreset.openSkyCruise, .urbanStopAndGo, .indoorWiFi, .cellularOnly, .dropoutAndJump] {
            let fixes = try generateTrajectory(request(for: preset, seed: 1))
            XCTAssertGreaterThan(fixes.count, 2)
        }
        XCTAssertThrowsError(try generateTrajectory(TrajectoryRequest(waypoints: [Waypoint(latitude: 0, longitude: 0)]))) { error in
            XCTAssertEqual(error as? TrajectoryError, .needTwoWaypoints)
        }
        var mixed = northRequest(meters: 10)
        mixed.waypoints[1].timeOffset = 5
        XCTAssertThrowsError(try generateTrajectory(mixed)) { error in
            XCTAssertEqual(error as? TrajectoryError, .mixedTimeOffsets)
        }
    }

    func testProviderStartsOnlyAfterStart() throws {
        let provider = try SyntheticLocationProvider(request: northRequest(meters: 40))
        XCTAssertNil(provider.nextFix())
        provider.start()
        let first = try XCTUnwrap(provider.nextFix())
        XCTAssertEqual(first.sample.latitude, 0, accuracy: 1e-9)
        provider.stop()
        XCTAssertNil(provider.nextFix())
        provider.start()
        XCTAssertEqual(try XCTUnwrap(provider.nextFix()).sample.timestamp, first.sample.timestamp)
    }
}

private func northPoint(meters: Double) -> LatLon {
    offsetENU(origin: LatLon(latitude: 0, longitude: 0), east: 0, north: meters)
}

private func northRequest(meters: Double) -> TrajectoryRequest {
    let end = northPoint(meters: meters)
    return TrajectoryRequest(
        waypoints: [
            Waypoint(latitude: 0, longitude: 0, elevation: 40),
            Waypoint(latitude: end.latitude, longitude: end.longitude, elevation: 40)
        ],
        cadence: 1,
        interpolation: .localENU,
        motion: .cruise(metersPerSecond: 10),
        scenario: .openSky,
        seed: 1,
        maxTurnRateDegreesPerSecond: 360,
        speedSmoothingAlpha: 1,
        stationaryDistanceMeters: 0.8,
        markSimulated: true,
        startedAt: Date(timeIntervalSince1970: 1_700_000_000),
        accuracyOverride: AccuracyOverride(
            horizontal: 5,
            vertical: 4,
            speedAccuracy: 0.2,
            courseAccuracy: 5,
            positionNoise: 0,
            altitudeNoise: 0
        )
    )
}

private func jumpRequest(jump: Bool, drop: Bool) -> TrajectoryRequest {
    var request = northRequest(meters: 200)
    request.jumpEvery = jump ? 6 : nil
    request.jumpMeters = jump ? 50 : 0
    request.dropoutTicks = drop ? [3, 4] : []
    return request
}
