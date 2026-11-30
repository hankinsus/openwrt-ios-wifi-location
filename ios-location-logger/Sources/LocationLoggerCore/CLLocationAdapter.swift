#if canImport(CoreLocation)
import CoreLocation
import Foundation

/// 把系统回调抄成 `LocationSample`。只复制字段，不改 isSimulatedBySoftware，也不调用任何设置定位的接口。
@available(iOS 15.0, macOS 12.0, watchOS 8.0, tvOS 15.0, *)
public extension LocationSample {
    init(location: CLLocation, receivedAt: Date = Date()) {
        let source: SourceInformationState
        if let info = location.sourceInformation {
            source = .present(
                simulatedBySoftware: info.isSimulatedBySoftware,
                producedByAccessory: info.isProducedByAccessory
            )
        } else {
            source = .absent
        }
        self.init(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            horizontalAccuracy: location.horizontalAccuracy,
            verticalAccuracy: location.verticalAccuracy,
            altitude: location.altitude,
            ellipsoidalAltitude: location.ellipsoidalAltitude,
            speed: location.speed,
            speedAccuracy: location.speedAccuracy,
            course: location.course,
            courseAccuracy: location.courseAccuracy,
            timestamp: location.timestamp,
            floorLevel: location.floor?.level,
            source: source,
            receivedAt: receivedAt
        )
    }
}
#endif
