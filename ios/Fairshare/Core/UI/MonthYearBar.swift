// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct MonthYearBar: View {
    let selectedMonth: YearMonth
    let onShift: (Int) -> Void
    let onSelect: (YearMonth) -> Void

    @State private var isPickerPresented = false

    var body: some View {
        HStack(spacing: 8) {
            Button {
                onShift(-1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Vorheriger Monat")

            Spacer(minLength: 8)

            Button {
                isPickerPresented = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .foregroundStyle(.tint)
                    Text(selectedMonth.displayTitle)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.quaternary.opacity(0.6), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Monat auswählen: \(selectedMonth.displayTitle)")

            Spacer(minLength: 8)

            Button {
                onShift(1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Nächster Monat")
        }
        .sheet(isPresented: $isPickerPresented) {
            MonthYearPickerSheet(
                initialMonth: selectedMonth,
                onConfirm: { newMonth in
                    onSelect(newMonth)
                }
            )
        }
    }
}

private struct MonthYearPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onConfirm: (YearMonth) -> Void

    @State private var selectedMonthNumber: Int
    @State private var selectedYear: Int

    private let yearOptions: [Int]

    init(initialMonth: YearMonth, onConfirm: @escaping (YearMonth) -> Void) {
        self.onConfirm = onConfirm
        _selectedMonthNumber = State(initialValue: initialMonth.month)
        _selectedYear = State(initialValue: initialMonth.year)
        let currentYear = YearMonth.current().year
        let minYear = min(currentYear - 5, initialMonth.year - 1)
        let maxYear = max(currentYear + 5, initialMonth.year + 1)
        self.yearOptions = Array(minYear...maxYear)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 0) {
                    Picker("Monat", selection: $selectedMonthNumber) {
                        ForEach(1...12, id: \.self) { month in
                            Text(YearMonth.monthNamesDE[month - 1]).tag(month)
                        }
                    }
                    .pickerStyle(.wheel)

                    Picker("Jahr", selection: $selectedYear) {
                        ForEach(yearOptions, id: \.self) { year in
                            Text(String(year)).tag(year)
                        }
                    }
                    .pickerStyle(.wheel)
                }
                .padding(.horizontal)

                Button("Aktueller Monat") {
                    let current = YearMonth.current()
                    selectedMonthNumber = current.month
                    selectedYear = current.year
                }
                .buttonStyle(.bordered)
            }
            .navigationTitle("Monat wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen") {
                        onConfirm(YearMonth(year: selectedYear, month: selectedMonthNumber))
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
