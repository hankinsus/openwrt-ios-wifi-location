import Foundation
import LocationLoggerCore
import XCTest
@testable import TrajectorySample

final class ReplayAndGPXTests: XCTestCase {
    func testReplaySkipsHeaderAndKeepsTheLoggedFlag() throws {
        let header = SessionHeader(
            sessionID: "session-replay",
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            device: SessionDeviceInfo(model: "iPhone", machineIdentifier: "iPhone8,2", systemName: "iOS", systemVersion: "15.8.8"),
            bundleIdentifier: "local.locationlogger.app",
            appVersion: "0.1.0"
        )
        let simulated = LocationSample(
            latitude: 35.1,
            longitude: 139.2,
            horizontalAccuracy: -1,
            verticalAccuracy: 4,
            altitude: 10,
            ellipsoidalAltitude: 41,
            speed: -1,
            speedAccuracy: -1,
            course: -1,
            courseAccuracy: -1,
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            floorLevel: nil,
            source: .present(simulatedBySoftware: true, producedByAccessory: false),
            receivedAt: Date(timeIntervalSince1970: 1_700_000_001)
        )
        let real = LocationSample(
            latitude: 35.2,
            longitude: 139.3,
            horizontalAccuracy: 5,
            verticalAccuracy: 6,
            altitude: 11,
            ellipsoidalAltitude: 42,
            speed: 1,
            speedAccuracy: 0.2,
            course: 10,
            courseAccuracy: 4,
            timestamp: Date(timeIntervalSince1970: 1_700_000_002),
            floorLevel: 0,
            source: .present(simulatedBySoftware: false, producedByAccessory: false),
            receivedAt: Date(timeIntervalSince1970: 1_700_000_002)
        )
        let jsonl = try [
            SessionCodec.headerLine(header),
            SessionCodec.fixLine(sessionID: header.sessionID, sample: simulated, now: simulated.receivedAt),
            SessionCodec.errorLine(sessionID: header.sessionID, message: "间隔"),
            SessionCodec.fixLine(sessionID: header.sessionID, sample: real, now: real.receivedAt)
        ].map(SessionCodec.encode).joined()

        let samples = try readLoggerFixes(jsonl)
        XCTAssertEqual(samples.map(\.latitude), [35.1, 35.2])
        XCTAssertEqual(samples[0].horizontalAccuracy, -1)
        XCTAssertEqual(samples[0].source.isSimulatedBySoftware, true)

        let provider = try ReplayLocationProvider(jsonl: jsonl, markSimulatedOverride: nil)
        provider.start()
        let first = try XCTUnwrap(provider.nextFix())
        XCTAssertEqual(first.origin, .replay)
        XCTAssertTrue(first.markedSimulated)
        XCTAssertEqual(first.sample.source.isSimulatedBySoftware, true)
        let second = try XCTUnwrap(provider.nextFix())
        XCTAssertFalse(second.markedSimulated)

        let overridden = try ReplayLocationProvider(jsonl: jsonl, markSimulatedOverride: true)
        overridden.start()
        _ = overridden.nextFix()
        let forced = try XCTUnwrap(overridden.nextFix())
        XCTAssertTrue(forced.markedSimulated)
        XCTAssertEqual(forced.sample.source.isSimulatedBySoftware, false)
    }

    func testMalformedReplay() {
        XCTAssertThrowsError(try readLoggerFixes("")) { error in
            XCTAssertEqual(error as? ReplayError, .empty)
        }
        XCTAssertThrowsError(try readLoggerFixes("{\"type\":\"header\",\"sessionID\":\"x\"}\n")) { error in
            XCTAssertEqual(error as? ReplayError, .noFixes)
        }
        XCTAssertThrowsError(try readLoggerFixes("{not json}")) { error in
            XCTAssertEqual(error as? ReplayError, .malformedLine(1))
        }
    }

    func testGPXTrackPoints() throws {
        let xml = """
        <?xml version="1.0"?>
        <gpx>
          <trk><trkseg>
            <trkpt lat="35.0" lon="139.0"><ele>40</ele><time>2026-01-01T00:00:00Z</time></trkpt>
            <trkpt lat="35.001" lon="139.002"><ele>41.5</ele><time>2026-01-01T00:01:00Z</time></trkpt>
          </trkseg></trk>
        </gpx>
        """
        let points = try waypoints(fromGPX: xml)
        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(points[0].timeOffset, 0)
        XCTAssertEqual(points[1].timeOffset, 60)
        XCTAssertEqual(points[0].elevation, 40)
        XCTAssertEqual(points[1].latitude, 35.001)
        XCTAssertEqual(points[1].longitude, 139.002)
    }

    func testGPXWithoutTimes() throws {
        let xml = """
        <gpx><trk><trkseg>
        <trkpt lat="1" lon="2"></trkpt>
        <trkpt lat="1.1" lon="2.2"></trkpt>
        </trkseg></trk></gpx>
        """
        let points = try waypoints(fromGPX: xml)
        XCTAssertNil(points[0].timeOffset)
        XCTAssertNil(points[1].timeOffset)
    }
}
