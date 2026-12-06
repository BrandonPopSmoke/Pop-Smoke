//
//  CSVExporter.swift
//  PulseLog (iPhone)
//
//  Writes episodes to a CSV file in the temp directory for sharing (AirDrop, Mail,
//  patient portal upload).
//

import Foundation

enum CSVExporter {
    static let header = [
        "Start", "End", "Duration (s)", "Symptom", "Severity", "Logged via", "Trigger",
        "Min HR", "Avg HR", "Max HR", "HR variability (bpm RMS)", "Recorded by"
    ]

    static func write(_ episodes: [Episode]) throws -> URL {
        let iso = ISO8601DateFormatter()
        iso.timeZone = .current
        iso.formatOptions = [.withInternetDateTime]

        func num(_ v: Double?) -> String { v.map { String(Int($0.rounded())) } ?? "" }

        var lines = [header.map(escape).joined(separator: ",")]
        for e in episodes.sorted(by: { $0.start < $1.start }) {
            let row: [String] = [
                iso.string(from: e.start),
                iso.string(from: e.end),
                String(Int(e.end.timeIntervalSince(e.start).rounded())),
                e.symptom.label,
                e.severity?.label ?? "Unspecified",
                e.source,
                e.trigger ?? "",
                num(e.minHR), num(e.avgHR), num(e.maxHR),
                e.variability.map { String(format: "%.1f", $0) } ?? "",
                e.recordedBy
            ]
            lines.append(row.map(escape).joined(separator: ","))
        }

        let stamp = Date().formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PulseLog-episodes-\(stamp).csv")
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// RFC 4180 quoting.
    private static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
