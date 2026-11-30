import XCTest
@testable import LocationLoggerCore

final class SessionLogTests: XCTestCase {
    func testDateRoundTripAndSessionID() {
        let date = Date(timeIntervalSince1970: 1_700_000_000.125)
        let text = LogDate.string(from: date)
        XCTAssertEqual(text, "2023-11-14T22:13:20.125Z")
        let parsed = LogDate.date(from: text)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed!.timeIntervalSince1970, date.timeIntervalSince1970, accuracy: 0.0005)

        let id = LogDate.makeSessionID(startedAt: date, unique: "ab-cd-ef-ghijkl")
        XCTAssertEqual(id, "session-20231114T221320Z-abcdefgh")
        XCTAssertFalse(id.contains(":"))
        XCTAssertFalse(id.contains(" "))
    }

    func testJSONLKeepsRawSentinelAndSimulatedFlag() throws {
        let directory = try makeTempDirectory()
        let header = makeHeader(sessionID: "session-test")
        let store = try SessionFileLog(directory: directory, header: header)
        let sample = makeSample(
            horizontal: -1,
            vertical: 3,
            speed: -1,
            speedAccuracy: -1,
            course: 12,
            courseAccuracy: -1,
            source: .present(simulatedBySoftware: true, producedByAccessory: false)
        )
        try store.appendFix(sample)
        var detector = TransitionDetector()
        let event = try XCTUnwrap(detector.observe(sample))
        try store.appendTransition(event)
        try store.appendError("说, \"无效\"")
        store.close()

        let jsonl = try String(contentsOf: store.jsonlURL, encoding: .utf8)
        XCTAssertTrue(jsonl.contains("不设置、不覆盖、不清除系统定位"))
        XCTAssertTrue(jsonl.contains("\"horizontalAccuracy\":-1"))
        XCTAssertTrue(jsonl.contains("\"isSimulatedBySoftware\":true"))
        XCTAssertTrue(jsonl.contains("\"deviceModel\":\"iPhone\""))
        XCTAssertTrue(jsonl.contains("\"systemVersion\":\"15.8.8\""))
        XCTAssertFalse(jsonl.contains("\"isSimulatedBySoftware\":false"))

        let lines = jsonl.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.count, 4)
        let headerLine = try SessionCodec.decode(lines[0])
        XCTAssertEqual(headerLine.type, "header")
        XCTAssertEqual(headerLine.machineIdentifier, "iPhone8,2")
        let fix = try SessionCodec.decode(lines[1])
        XCTAssertEqual(fix.sample?.horizontalAccuracy, -1)
        XCTAssertEqual(fix.sample?.source.isSimulatedBySoftware, true)
        XCTAssertEqual(fix.sample?.speed, -1)
        XCTAssertEqual(fix.formatted?.text(for: "horizontalAccuracy"), "无效")
        XCTAssertEqual(fix.formatted?.text(for: "simulatedBySoftware"), "是")
        XCTAssertEqual(fix.formatted?.text(for: "course"), "无效")
        let transition = try SessionCodec.decode(lines[2])
        XCTAssertEqual(transition.transition?.text, event.text)
        let error = try SessionCodec.decode(lines[3])
        XCTAssertEqual(error.type, "error")
        XCTAssertEqual(error.message, "说, \"无效\"")

        let csv = try String(contentsOf: store.csvURL, encoding: .utf8)
        XCTAssertTrue(csv.hasPrefix(SessionCSV.header))
        XCTAssertTrue(csv.contains("-1.00000000"))
        XCTAssertTrue(csv.contains("\"说, \"\"无效\"\"\""))
        let headerRow = csv.split(separator: "\n").map(String.init)[1]
        XCTAssertTrue(headerRow.contains("iPhone8,2"))
        XCTAssertTrue(headerRow.contains("15.8.8"))
    }

    func testRemoveFilesThenAppendFails() throws {
        let directory = try makeTempDirectory()
        let store = try SessionFileLog(directory: directory, header: makeHeader(sessionID: "session-remove"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.jsonlURL.path))
        try store.removeFiles()
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.jsonlURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.csvURL.path))
        XCTAssertThrowsError(try store.appendFix(makeSample()))
    }

    func testCSVFieldQuotesCommas() {
        XCTAssertEqual(SessionCSV.field("plain"), "plain")
        XCTAssertEqual(SessionCSV.field("a,b"), "\"a,b\"")
        XCTAssertEqual(SessionCSV.field("say \"no\""), "\"say \"\"no\"\"\"")
    }
}

func makeHeader(sessionID: String = "session-unit") -> SessionHeader {
    SessionHeader(
        sessionID: sessionID,
        startedAt: Date(timeIntervalSince1970: 1_700_000_000),
        device: SessionDeviceInfo(
            model: "iPhone",
            machineIdentifier: "iPhone8,2",
            systemName: "iOS",
            systemVersion: "15.8.8"
        ),
        bundleIdentifier: "local.locationlogger.app",
        appVersion: "0.1.0"
    )
}

func makeSample(
    latitude: Double = 35.6812361,
    longitude: Double = 139.7671250,
    horizontal: Double = 5,
    vertical: Double = 4,
    altitude: Double = 12,
    ellipsoid: Double? = 43,
    speed: Double = 1.25,
    speedAccuracy: Double = 0.3,
    course: Double = 90,
    courseAccuracy: Double = 5,
    floor: Int? = nil,
    source: SourceInformationState = .absent,
    timestamp: TimeInterval = 1_700_000_000,
    receivedAt: TimeInterval = 1_700_000_010
) -> LocationSample {
    LocationSample(
        latitude: latitude,
        longitude: longitude,
        horizontalAccuracy: horizontal,
        verticalAccuracy: vertical,
        altitude: altitude,
        ellipsoidalAltitude: ellipsoid,
        speed: speed,
        speedAccuracy: speedAccuracy,
        course: course,
        courseAccuracy: courseAccuracy,
        timestamp: Date(timeIntervalSince1970: timestamp),
        floorLevel: floor,
        source: source,
        receivedAt: Date(timeIntervalSince1970: receivedAt)
    )
}

func makeTempDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("location-logger-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
