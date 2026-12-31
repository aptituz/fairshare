// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct AmountRow: View {
    let title: String
    var subtitle: String?
    let amount: Decimal?
    var isEmphasized: Bool = false
    var titleColor: Color?
    var amountColor: Color?
    var useTintForAmount: Bool = false
    var badgeText: String?
    var deviation: OverviewComparison.Result?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(title)
                        .font(isEmphasized ? .body.weight(.semibold) : .body)
                        .foregroundStyle(titleColor ?? .primary)

                    if let badgeText {
                        Text(badgeText)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(titleColor ?? .blue)
                    }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            ComparedAmount(plan: amount, result: deviation)
                .font(isEmphasized ? .body.weight(.semibold) : .body)
                .monospacedDigit()
                .foregroundStyle(resolvedAmountStyle)
                .lineLimit(1)
                .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }

    private var resolvedAmountStyle: AnyShapeStyle {
        if let amountColor {
            return AnyShapeStyle(amountColor)
        }
        if useTintForAmount {
            return AnyShapeStyle(.tint)
        }
        return AnyShapeStyle(.primary)
    }
}

struct ComparedAmount: View {
    @Environment(\.colorScheme) private var scheme
    let plan: Decimal?
    let result: OverviewComparison.Result?

    var body: some View {
        if let result, result.hasDeviation {
            let actual = FairshareCurrencyFormatter.format(result.actual)
            let sign = result.delta > 0 ? "+" : ""
            Text(actual)
                .foregroundStyle(tint(for: result.delta))
                .accessibilityLabel(
                    "Ist \(actual), Plan \(FairshareCurrencyFormatter.format(plan)), Abweichung \(sign)\(FairshareCurrencyFormatter.format(result.delta))"
                )
        } else {
            Text(FairshareCurrencyFormatter.format(plan))
        }
    }

    private func tint(for delta: Decimal) -> Color {
        if scheme == .dark { return delta > 0 ? .green : .red }
        return delta > 0 ? Color(red: 0.02, green: 0.40, blue: 0.22) : Color(red: 0.72, green: 0.10, blue: 0.15)
    }
}
