#if canImport(CoreLocation)
import CoreLocation
import Foundation

/// 只在内存里构造一个 CLLocation，交给你自己的代码。
/// 不使用 CLLocationManager，也不把这个对象交给系统定位服务。
/// `softwareSimulationState` 用的是 `AppFix.markedSimulated`，用来测你自己的分支。
@available(iOS 15.0, macOS 12.0, watchOS 8.0, tvOS 15.0, *)
public func makeSampleCLLocation(_ fix: AppFix) -> CLLocation {
    let accessory: Bool
    if case .present(_, let produced) = fix.sample.source {
        accessory = produced
    } else {
        accessory = false
    }
    let info = CLLocationSourceInformation(
        softwareSimulationState: fix.markedSimulated,
        andExternalAccessoryState: accessory
    )
    return CLLocation(
        coordinate: CLLocationCoordinate2D(latitude: fix.sample.latitude, longitude: fix.sample.longitude),
        altitude: fix.sample.altitude,
        horizontalAccuracy: fix.sample.horizontalAccuracy,
        verticalAccuracy: fix.sample.verticalAccuracy,
        course: fix.sample.course,
        courseAccuracy: fix.sample.courseAccuracy,
        speed: fix.sample.speed,
        speedAccuracy: fix.sample.speedAccuracy,
        timestamp: fix.sample.timestamp,
        sourceInfo: info
    )
}
#endif
