// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct YearBar: View {
    let selectedYear: Int
    let onShift: (Int) -> Void
    let onSelect: (Int) -> Void

    private var yearOptions: [Int] {
        let current = YearMonth.current().year
        let minYear = min(current - 5, selectedYear - 2)
        let maxYear = max(current + 5, selectedYear + 2)
        return Array(minYear...maxYear)
    }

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
            .accessibilityLabel("Vorheriges Jahr")

            Spacer(minLength: 8)

            Menu {
                ForEach(yearOptions, id: \.self) { year in
                    Button {
                        onSelect(year)
                    } label: {
                        if year == selectedYear {
                            Label(String(year), systemImage: "checkmark")
                        } else {
                            Text(String(year))
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .foregroundStyle(.tint)
                    Text(String(selectedYear))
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
            .accessibilityLabel("Jahr auswählen: \(selectedYear)")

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
            .accessibilityLabel("Nächstes Jahr")
        }
    }
}
