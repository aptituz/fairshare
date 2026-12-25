// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct AmountRow: View {
    let title: String
    var subtitle: String? = nil
    let amount: Decimal?
    var isEmphasized: Bool = false
    var titleColor: Color? = nil
    var amountColor: Color? = nil
    var useTintForAmount: Bool = false
    var badgeText: String? = nil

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
            Text(FairshareCurrencyFormatter.format(amount))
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
