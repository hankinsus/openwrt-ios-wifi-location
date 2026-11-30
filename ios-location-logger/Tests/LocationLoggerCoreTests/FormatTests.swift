import XCTest
@testable import LocationLoggerCore

final class FormatTests: XCTestCase {
    func testNegativeSentinelsDisplayAsInvalidWhileRawLineKeepsNumbers() {
        let sample = makeSample(
            horizontal: -1,
            vertical: -1,
            altitude: 12.3,
            ellipsoid: 40,
            speed: -1,
            speedAccuracy: -1,
            course: -1,
            courseAccuracy: -1
        )
        let formatted = formatFix(sample, now: sample.receivedAt)
        XCTAssertEqual(formatted.text(for: "horizontalAccuracy"), "无效")
        XCTAssertEqual(formatted.text(for: "verticalAccuracy"), "无效")
        XCTAssertEqual(formatted.text(for: "altitude"), "无效")
        XCTAssertEqual(formatted.text(for: "ellipsoidalAltitude"), "无效")
        XCTAssertEqual(formatted.text(for: "speed"), "无效")
        XCTAssertEqual(formatted.text(for: "speedAccuracy"), "无效")
        XCTAssertEqual(formatted.text(for: "course"), "无效")
        XCTAssertEqual(formatted.text(for: "courseAccuracy"), "无效")
        XCTAssertEqual(formatted.coordinateNote, "水平精度为负或不是有限数，系统认为这一组经纬度无效。")
        XCTAssertEqual(sample.horizontalAccuracy, -1)
        XCTAssertEqual(sample.speed, -1)
        let raw = rawLogLine(sample)
        XCTAssertTrue(raw.contains("水平精度 -1.0000000"))
        XCTAssertTrue(raw.contains("速度 -1.0000000"))
        XCTAssertFalse(raw.contains("无效"))
    }

    func testValidZeroSpeedAndCourseStayNumeric() {
        let sample = makeSample(speed: 0, speedAccuracy: 0, course: 0, courseAccuracy: 0)
        let formatted = formatFix(sample, now: sample.receivedAt)
        XCTAssertEqual(formatted.text(for: "speed"), "0.00 米/秒")
        XCTAssertEqual(formatted.text(for: "course"), "0.0°")
        XCTAssertEqual(formatted.text(for: "speedAccuracy"), "0.00 米/秒")
        XCTAssertNil(formatted.coordinateNote)
    }

    func testNegativeSpeedAccuracyInvalidatesOtherwisePositiveSpeed() {
        let sample = makeSample(speed: 1.25, speedAccuracy: -1, course: 90, courseAccuracy: 5)
        let formatted = formatFix(sample, now: sample.receivedAt)
        XCTAssertEqual(formatted.text(for: "speed"), "无效")
        XCTAssertEqual(formatted.text(for: "speedAccuracy"), "无效")
        XCTAssertEqual(formatted.text(for: "course"), "90.0°")
        XCTAssertEqual(sample.speed, 1.25)
    }

    func testAltitudeBelowSeaLevelStaysVisibleWhenVerticalAccuracyIsValid() {
        let sample = makeSample(vertical: 4, altitude: -3.5, ellipsoid: -3.5)
        let formatted = formatFix(sample, now: sample.receivedAt)
        XCTAssertEqual(formatted.text(for: "altitude"), "-3.5 米")
        XCTAssertEqual(formatted.text(for: "ellipsoidalAltitude"), "-3.5 米")
        XCTAssertEqual(formatted.text(for: "verticalAccuracy"), "4.0 米")
    }

    func testMissingFloorEllipsoidAndSourceSayUnavailable() {
        let sample = makeSample(ellipsoid: nil, floor: nil, source: .absent)
        let formatted = formatFix(sample, now: sample.receivedAt)
        XCTAssertEqual(formatted.text(for: "ellipsoidalAltitude"), "未提供")
        XCTAssertEqual(formatted.text(for: "floor"), "未提供")
        XCTAssertEqual(formatted.text(for: "simulatedBySoftware"), "未提供")
        XCTAssertEqual(formatted.text(for: "producedByAccessory"), "未提供")
        XCTAssertEqual(formatted.sourceSummary, "系统未提供 sourceInformation")
    }

    func testFloorZeroIsARealLevel() {
        let sample = makeSample(floor: 0)
        XCTAssertEqual(formatFix(sample, now: sample.receivedAt).text(for: "floor"), "0")
    }

    func testSimulatedFlagsAreShownAndNotRewritten() {
        let simulated = makeSample(source: .present(simulatedBySoftware: true, producedByAccessory: false))
        let formatted = formatFix(simulated, now: simulated.receivedAt)
        XCTAssertEqual(formatted.text(for: "simulatedBySoftware"), "是")
        XCTAssertEqual(formatted.text(for: "producedByAccessory"), "否")
        XCTAssertEqual(formatted.sourceSummary, "系统标记为软件模拟")
        XCTAssertEqual(simulated.source.isSimulatedBySoftware, true)

        let accessory = makeSample(source: .present(simulatedBySoftware: false, producedByAccessory: true))
        XCTAssertEqual(formatFix(accessory, now: accessory.receivedAt).sourceSummary, "系统标记为外设产生")
        let both = makeSample(source: .present(simulatedBySoftware: true, producedByAccessory: true))
        XCTAssertEqual(
            formatFix(both, now: both.receivedAt).sourceSummary,
            "系统标记为软件模拟，且由外设产生"
        )
        let neither = makeSample(source: .present(simulatedBySoftware: false, producedByAccessory: false))
        XCTAssertEqual(
            formatFix(neither, now: neither.receivedAt).sourceSummary,
            "系统未标记为软件模拟或外设产生"
        )
    }

    func testAgeUsesTheClockPassedIn() {
        let sample = makeSample(timestamp: 1_700_000_000, receivedAt: 1_700_000_000)
        let now = Date(timeIntervalSince1970: 1_700_000_012.5)
        XCTAssertEqual(formatFix(sample, now: now).text(for: "age"), "12.5 秒")
        let early = Date(timeIntervalSince1970: 1_699_999_998)
        XCTAssertEqual(formatFix(sample, now: early).text(for: "age"), "超前 2.0 秒")
    }

    func testNonFiniteAccuracyIsInvalid() {
        let sample = makeSample(horizontal: .nan, speed: .infinity, speedAccuracy: 1, course: .nan, courseAccuracy: 1)
        let formatted = formatFix(sample, now: sample.receivedAt)
        XCTAssertEqual(formatted.text(for: "horizontalAccuracy"), "无效")
        XCTAssertEqual(formatted.text(for: "speed"), "无效")
        XCTAssertEqual(formatted.text(for: "course"), "无效")
        XCTAssertNotNil(formatted.coordinateNote)
    }
}

final class AuthorizationCopyTests: XCTestCase {
    func testDeniedAndRestrictedBlockRecording() {
        let denied = authorizationCopy(status: .denied, precise: nil)
        XCTAssertEqual(denied.statusLabel, "已拒绝")
        XCTAssertTrue(denied.blocksRecording)
        XCTAssertTrue(denied.explanation.contains("隐私与安全性"))
        XCTAssertTrue(denied.explanation.contains("隐私 → 定位服务"))
        XCTAssertTrue(denied.explanation.contains("没有别的通道"))

        let restricted = authorizationCopy(status: .restricted, precise: true)
        XCTAssertEqual(restricted.statusLabel, "受限制")
        XCTAssertTrue(restricted.blocksRecording)
        XCTAssertTrue(restricted.explanation.contains("不会改系统定位"))
    }

    func testWhenInUseShowsPreciseOrApproximate() {
        let full = authorizationCopy(status: .whenInUse, precise: true)
        XCTAssertEqual(full.statusLabel, "使用期间允许")
        XCTAssertEqual(full.accuracyLabel, "精确")
        XCTAssertFalse(full.blocksRecording)

        let reduced = authorizationCopy(status: .whenInUse, precise: false)
        XCTAssertEqual(reduced.accuracyLabel, "大致")
        XCTAssertTrue(reduced.explanation.contains("请求精确位置"))
        XCTAssertTrue(reduced.explanation.contains("只读"))
    }

    func testAlwaysAuthorizationIsReportedAsIs() {
        let copy = authorizationCopy(status: .always, precise: true)
        XCTAssertEqual(copy.statusLabel, "始终允许")
        XCTAssertTrue(copy.explanation.contains("不会把它改成别的状态"))
        XCTAssertFalse(copy.blocksRecording)
    }

    func testNotDeterminedDoesNotBlock() {
        let copy = authorizationCopy(status: .notDetermined, precise: nil)
        XCTAssertEqual(copy.statusLabel, "未决定")
        XCTAssertFalse(copy.blocksRecording)
    }
}

final class TransitionTests: XCTestCase {
    func testSimulatedOnClearThenOff() {
        var log = SessionLog(header: makeHeader())
        let on = makeSample(
            source: .present(simulatedBySoftware: true, producedByAccessory: false),
            timestamp: 1_700_000_000,
            receivedAt: 1_700_000_001
        )
        let cleared = makeSample(source: .absent, timestamp: 1_700_000_002, receivedAt: 1_700_000_003)
        let off = makeSample(
            source: .present(simulatedBySoftware: false, producedByAccessory: false),
            timestamp: 1_700_000_004,
            receivedAt: 1_700_000_005
        )
        XCTAssertEqual(log.append(on)?.text, "初始：软件模拟 是，外设产生 否")
        XCTAssertNil(log.append(on))
        XCTAssertEqual(
            log.append(cleared)?.text,
            "sourceInformation 变为未提供（之前：软件模拟 是，外设产生 否）"
        )
        XCTAssertEqual(
            log.append(off)?.text,
            "sourceInformation 出现（软件模拟 否，外设产生 否）"
        )
        XCTAssertEqual(log.fixes.count, 4)
        XCTAssertEqual(log.transitions.map(\.changes), [
            [.initial],
            [.sourceBecameAbsent],
            [.sourceBecamePresent]
        ])
        XCTAssertEqual(log.transitions[1].locationTimestamp, cleared.timestamp)
        XCTAssertEqual(on.source.isSimulatedBySoftware, true)
    }

    func testDirectFlagFlipWhileSourceStaysPresent() {
        var log = SessionLog(header: makeHeader())
        _ = log.append(makeSample(source: .present(simulatedBySoftware: false, producedByAccessory: false)))
        let event = log.append(makeSample(
            source: .present(simulatedBySoftware: true, producedByAccessory: true),
            timestamp: 1_700_000_030
        ))
        XCTAssertEqual(event?.changes, [.simulatedBySoftwareChanged, .producedByAccessoryChanged])
        XCTAssertEqual(event?.text, "软件模拟 否 → 是；外设产生 否 → 是")
    }

    func testAccessoryFlipAlone() {
        var detector = TransitionDetector()
        _ = detector.observe(makeSample(source: .present(simulatedBySoftware: false, producedByAccessory: false)))
        let event = detector.observe(makeSample(
            source: .present(simulatedBySoftware: false, producedByAccessory: true),
            timestamp: 1_700_000_040
        ))
        XCTAssertEqual(event?.changes, [.producedByAccessoryChanged])
        XCTAssertEqual(event?.text, "外设产生 否 → 是")
    }

    func testBecomingAbsentDoesNotAlsoClaimFlagsFlippedToFalse() {
        var detector = TransitionDetector()
        _ = detector.observe(makeSample(source: .present(simulatedBySoftware: true, producedByAccessory: false)))
        let event = detector.observe(makeSample(source: .absent, timestamp: 1_700_000_050))
        XCTAssertEqual(event?.changes, [.sourceBecameAbsent])
    }
}
