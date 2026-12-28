// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct YearMonthFormPicker: View {
    let title: String
    @Binding var selection: YearMonth
    var yearRange: Int = 20

    private var yearOptions: [Int] {
        let current = YearMonth.current().year
        let minYear = min(current - yearRange, selection.year - 1)
        let maxYear = max(current + yearRange, selection.year + 1)
        return Array(minYear...maxYear)
    }

    var body: some View {
        HStack {
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer()
            Picker("Monat", selection: monthBinding) {
                ForEach(1...12, id: \.self) { month in
                    Text(YearMonth.monthNamesDE[month - 1]).tag(month)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()

            Picker("Jahr", selection: yearBinding) {
                ForEach(yearOptions, id: \.self) { year in
                    Text(String(year)).tag(year)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
    }

    private var monthBinding: Binding<Int> {
        Binding(
            get: { selection.month },
            set: { selection = YearMonth(year: selection.year, month: $0) }
        )
    }

    private var yearBinding: Binding<Int> {
        Binding(
            get: { selection.year },
            set: { selection = YearMonth(year: $0, month: selection.month) }
        )
    }
}

struct OptionalYearMonthFormPicker: View {
    let title: String
    @Binding var selection: YearMonth?
    let defaultMonth: YearMonth
    var yearRange: Int = 20

    var body: some View {
        Toggle(title, isOn: isEnabledBinding)
        if selection != nil {
            YearMonthFormPicker(
                title: "Monat & Jahr",
                selection: unwrappedBinding,
                yearRange: yearRange
            )
        }
    }

    private var isEnabledBinding: Binding<Bool> {
        Binding(
            get: { selection != nil },
            set: { enabled in
                selection = enabled ? (selection ?? defaultMonth) : nil
            }
        )
    }

    private var unwrappedBinding: Binding<YearMonth> {
        Binding(
            get: { selection ?? defaultMonth },
            set: { selection = $0 }
        )
    }
}
