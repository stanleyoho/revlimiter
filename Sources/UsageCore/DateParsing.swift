import Foundation

public enum DateParsing {
    /// Parses ISO-8601 with or without fractional seconds; offset `+00:00` or `Z`.
    public static func iso8601(_ s: String) -> Date? {
        let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        if let d = try? withFraction.parse(s) { return d }
        return try? Date.ISO8601FormatStyle().parse(s)
    }
}
