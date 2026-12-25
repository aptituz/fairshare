// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum DecimalInputParser {
    static func parse(_ rawValue: String) -> Decimal? {
        let trimmed =
            rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard !trimmed.isEmpty else {
            return nil
        }

        let normalized: String
        if trimmed.contains(",") && trimmed.contains(".") {
            // Determine which separator is the decimal separator by last occurrence.
            if let lastComma = trimmed.lastIndex(of: ","),
                let lastDot = trimmed.lastIndex(of: "."),
                lastComma > lastDot
            {
                normalized =
                    trimmed
                    .replacingOccurrences(of: ".", with: "")
                    .replacingOccurrences(of: ",", with: ".")
            } else {
                normalized = trimmed.replacingOccurrences(of: ",", with: "")
            }
        } else if trimmed.contains(",") {
            normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        } else {
            normalized = trimmed
        }

        return Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    }

    static func formatForInput(_ value: Decimal?) -> String {
        guard let value else { return "" }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
    }
}

enum ISODateHelper {
    private static func makeFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }

    static func date(from isoString: String?) -> Date? {
        guard let isoString, !isoString.isEmpty else { return nil }
        let prefix = String(isoString.prefix(10))
        return makeFormatter().date(from: prefix)
    }

    static func isoString(from date: Date) -> String {
        makeFormatter().string(from: date)
    }

    static func monthStartISOString(for month: YearMonth) -> String {
        "\(month.apiString)-01"
    }

    static func monthEndISOString(for month: YearMonth) -> String {
        var components = DateComponents()
        components.year = month.year
        components.month = month.month
        components.day = 1
        let calendar = Calendar(identifier: .gregorian)
        guard let start = calendar.date(from: components),
            let range = calendar.range(of: .day, in: .month, for: start)
        else {
            return "\(month.apiString)-28"
        }
        return String(format: "%04d-%02d-%02d", month.year, month.month, range.count)
    }

    static func yearMonth(from isoDateString: String?) -> YearMonth? {
        guard let isoDateString, isoDateString.count >= 7 else { return nil }
        return YearMonth(apiString: String(isoDateString.prefix(7)))
    }

    static func displayDate(_ isoString: String?) -> String {
        guard let date = date(from: isoString) else {
            return isoString ?? "—"
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}
