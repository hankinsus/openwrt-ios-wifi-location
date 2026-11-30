import Foundation
import LocationLoggerCore

public enum ReplayError: Error, Equatable {
    case empty
    case malformedLine(Int)
    case noFixes
}

public func readLoggerFixes(_ jsonl: String) throws -> [LocationSample] {
    let trimmed = jsonl.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { throw ReplayError.empty }
    var samples: [LocationSample] = []
    var lineNumber = 0
    for raw in trimmed.split(whereSeparator: \.isNewline) {
        lineNumber += 1
        let line = String(raw).trimmingCharacters(in: .whitespaces)
        if line.isEmpty { continue }
        let decoded: SessionLine
        do {
            decoded = try SessionCodec.decode(line)
        } catch {
            throw ReplayError.malformedLine(lineNumber)
        }
        if decoded.type == "fix", let sample = decoded.sample {
            samples.append(sample)
        }
    }
    if samples.isEmpty { throw ReplayError.noFixes }
    return samples
}

public final class ReplayLocationProvider: LocationProvider {
    private let fixes: [AppFix]
    private var index = 0
    private var started = false

    public init(jsonl: String, markSimulatedOverride: Bool?) throws {
        let samples = try readLoggerFixes(jsonl)
        fixes = samples.map { sample in
            AppFix(
                sample: sample,
                origin: .replay,
                markedSimulated: markSimulatedOverride ?? (sample.source.isSimulatedBySoftware ?? false)
            )
        }
    }

    public func start() {
        started = true
        index = 0
    }

    public func stop() {
        started = false
    }

    public func nextFix() -> AppFix? {
        guard started, index < fixes.count else { return nil }
        let fix = fixes[index]
        index += 1
        return fix
    }
}
