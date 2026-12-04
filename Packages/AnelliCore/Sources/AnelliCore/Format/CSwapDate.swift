import Foundation

public enum CSwapDate {
    public static func parse(_ text: String) -> Date? {
        let whole = removingFraction(from: text)
        return try? Date(whole, strategy: Date.ISO8601FormatStyle())
    }

    private static func removingFraction(from text: String) -> String {
        guard let dot = text.firstIndex(of: ".") else { return text }
        let digitsEnd = text[text.index(after: dot)...].firstIndex { !$0.isNumber } ?? text.endIndex
        return String(text[..<dot] + text[digitsEnd...])
    }
}
