// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

struct YearMonth: Equatable, Hashable, Comparable, Sendable {
    let year: Int
    let month: Int

    static let monthNamesDE: [String] = [
        "Januar",
        "Februar",
        "März",
        "April",
        "Mai",
        "Juni",
        "Juli",
        "August",
        "September",
        "Oktober",
        "November",
        "Dezember",
    ]

    init(year: Int, month: Int) {
        let normalizedMonth = min(max(month, 1), 12)
        self.year = year
        self.month = normalizedMonth
    }

    init?(apiString: String) {
        let parts = apiString.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              (1...12).contains(month),
              (1900...9999).contains(year)
        else {
            return nil
        }
        self.year = year
        self.month = month
    }

    static func current(calendar: Calendar = .current, date: Date = Date()) -> YearMonth {
        let components = calendar.dateComponents([.year, .month], from: date)
        return YearMonth(
            year: components.year ?? 2026,
            month: components.month ?? 1
        )
    }

    var apiString: String {
        String(format: "%04d-%02d", year, month)
    }

    var monthName: String {
        Self.monthNamesDE[month - 1]
    }

    var displayTitle: String {
        "\(monthName) \(year)"
    }

    func adding(months delta: Int) -> YearMonth {
        let totalMonths = year * 12 + (month - 1) + delta
        let newYear = Int(floor(Double(totalMonths) / 12.0))
        let newMonth = ((totalMonths % 12) + 12) % 12 + 1
        return YearMonth(year: newYear, month: newMonth)
    }

    static func < (lhs: YearMonth, rhs: YearMonth) -> Bool {
        if lhs.year != rhs.year {
            return lhs.year < rhs.year
        }
        return lhs.month < rhs.month
    }
}
