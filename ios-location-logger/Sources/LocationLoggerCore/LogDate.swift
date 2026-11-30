import Foundation

/// 日志里的时间用 UTC，精确到毫秒，固定以 Z 结尾。
/// 不依赖系统时区，同一条定位在不同电脑上读出来是同一个字符串。
public enum LogDate {
    public static func string(from date: Date) -> String {
        let milliseconds = millisecondsSince1970(date)
        let whole = milliseconds / 1000
        let millis = Int(milliseconds % 1000)
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let prefix = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(whole)))
        return String(format: "%@.%03dZ", locale: Locale(identifier: "en_US_POSIX"), prefix, millis)
    }

    /// 文件名里不能有冒号。
    public static func fileStamp(from date: Date) -> String {
        let milliseconds = millisecondsSince1970(date)
        let whole = milliseconds / 1000
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(whole)))
    }

    public static func date(from string: String) -> Date? {
        guard string.hasSuffix("Z") else { return nil }
        let body = String(string.dropLast())
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return nil }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        guard let base = formatter.date(from: String(parts[0])) else { return nil }
        var millis = 0
        if parts.count == 2 {
            let fraction = String(parts[1])
            guard !fraction.isEmpty, fraction.allSatisfy(\.isNumber), fraction.count <= 3 else { return nil }
            let padded = fraction.padding(toLength: 3, withPad: "0", startingAt: 0)
            guard let value = Int(padded) else { return nil }
            millis = value
        }
        return base.addingTimeInterval(TimeInterval(millis) / 1000)
    }

    public static func makeSessionID(startedAt: Date, unique: String) -> String {
        let stamp = fileStamp(from: startedAt)
        let cleaned = unique.filter { $0.isLetter || $0.isNumber }
        let suffix = cleaned.isEmpty ? "id" : String(cleaned.prefix(8))
        return "session-\(stamp)-\(suffix)"
    }

    private static func millisecondsSince1970(_ date: Date) -> Int64 {
        let interval = date.timeIntervalSince1970
        guard interval.isFinite else { return 0 }
        return Int64((interval * 1000).rounded())
    }
}
