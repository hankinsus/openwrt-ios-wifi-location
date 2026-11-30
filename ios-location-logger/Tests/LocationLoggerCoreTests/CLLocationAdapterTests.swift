#if canImport(CoreLocation)
import CoreLocation
import XCTest
@testable import LocationLoggerCore

@available(iOS 15.0, macOS 12.0, *)
final class CLLocationAdapterTests: XCTestCase {
    func testConstructedSourceInfoIsCopiedVerbatim() {
        let received = Date(timeIntervalSince1970: 1_700_000_020)
        let simulated = CLLocationSourceInformation(softwareSimulationState: true, andExternalAccessoryState: false)
        let location = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 35.6812, longitude: 139.7671),
            altitude: 40,
            horizontalAccuracy: 5,
            verticalAccuracy: 8,
            course: 90,
            courseAccuracy: 10,
            speed: 1.25,
            speedAccuracy: 0.3,
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            sourceInfo: simulated
        )
        let sample = LocationSample(location: location, receivedAt: received)
        XCTAssertEqual(sample.latitude, 35.6812)
        XCTAssertEqual(sample.longitude, 139.7671)
        XCTAssertEqual(sample.altitude, 40)
        XCTAssertEqual(sample.speed, 1.25)
        XCTAssertEqual(sample.source, .present(simulatedBySoftware: true, producedByAccessory: false))
        XCTAssertEqual(sample.receivedAt, received)
        XCTAssertEqual(formatFix(sample, now: received).text(for: "simulatedBySoftware"), "是")
    }

    func testAccessoryFlagAndMissingSourceInfo() {
        let accessory = CLLocationSourceInformation(softwareSimulationState: false, andExternalAccessoryState: true)
        let withAccessory = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2),
            altitude: 3,
            horizontalAccuracy: 4,
            verticalAccuracy: 5,
            course: 6,
            courseAccuracy: 7,
            speed: 8,
            speedAccuracy: 9,
            timestamp: Date(timeIntervalSince1970: 10),
            sourceInfo: accessory
        )
        XCTAssertEqual(
            LocationSample(location: withAccessory, receivedAt: Date(timeIntervalSince1970: 11)).source,
            .present(simulatedBySoftware: false, producedByAccessory: true)
        )

        let plain = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2),
            altitude: 3,
            horizontalAccuracy: 4,
            verticalAccuracy: 5,
            course: 6,
            speed: 8,
            timestamp: Date(timeIntervalSince1970: 10)
        )
        XCTAssertEqual(
            LocationSample(location: plain, receivedAt: Date(timeIntervalSince1970: 11)).source,
            .absent
        )
    }
}
#endif
