#if canImport(CoreLocation)
import CoreLocation
import XCTest
@testable import TrajectorySample

@available(iOS 15.0, macOS 12.0, *)
final class CLLocationBuildTests: XCTestCase {
    func testConstructedLocationCarriesTheInAppFlagOnly() throws {
        let provider = try makeSampleProvider(.synthetic(.openSkyCruise, seed: 4, markSimulated: true))
        provider.start()
        let fix = try XCTUnwrap(provider.nextFix())
        let location = makeSampleCLLocation(fix)
        XCTAssertEqual(location.coordinate.latitude, fix.sample.latitude)
        XCTAssertEqual(location.sourceInformation?.isSimulatedBySoftware, true)
        XCTAssertEqual(location.sourceInformation?.isProducedByAccessory, false)
        XCTAssertEqual(fix.origin, .synthetic)
    }
}
#endif
