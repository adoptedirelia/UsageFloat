import Foundation

/// A single progress bar (the fraction always means used), or a text-only statistic.
struct MeterLine: Codable, Equatable {
    let title: String
    let value: String
    let fraction: Double?
    let reset: Date?
    init(_ title: String, _ value: String, fraction: Double? = nil, reset: Date? = nil) {
        self.title = title
        self.value = value
        self.fraction = fraction.flatMap { $0.isFinite ? min(1, max(0, $0)) : nil }
        self.reset = reset
    }
}

struct MeterReading: Codable, Equatable {
    let lines: [MeterLine]
    let source: String
    let detail: String
    let asOf: Date?
    init(_ lines: [MeterLine], source: String, detail: String, asOf: Date? = nil) {
        self.lines = lines
        self.source = source
        self.detail = detail
        self.asOf = asOf
    }
}
