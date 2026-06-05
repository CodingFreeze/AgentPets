import Foundation

public enum JSONCoding {
    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(DateCoding.string(from: date))
        }
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return encoder
    }

    public static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            return try DateCoding.date(from: value)
        }
        return decoder
    }
}

private enum DateCoding {
    static func string(from date: Date) -> String {
        let interval = date.timeIntervalSince1970
        var seconds = floor(interval)
        var nanoseconds = Int(((interval - seconds) * 1_000_000_000).rounded())

        if nanoseconds >= 1_000_000_000 {
            seconds += 1
            nanoseconds = 0
        }

        return "\(baseFormatter.string(from: Date(timeIntervalSince1970: seconds))).\(String(format: "%09d", nanoseconds))Z"
    }

    static func date(from value: String) throws -> Date {
        let trimmed = value.hasSuffix("Z") ? String(value.dropLast()) : value
        let parts = trimmed.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)

        guard let base = baseFormatter.date(from: String(parts[0])) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: [],
                    debugDescription: "Invalid ISO8601 date: \(value)"
                )
            )
        }

        guard parts.count == 2 else {
            return base
        }

        let fraction = String(parts[1].prefix(9))
            .padding(toLength: 9, withPad: "0", startingAt: 0)
        guard let nanoseconds = Double(fraction) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: [],
                    debugDescription: "Invalid ISO8601 fractional seconds: \(value)"
                )
            )
        }

        return Date(timeInterval: nanoseconds / 1_000_000_000, since: base)
    }

    private static var baseFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter
    }
}
