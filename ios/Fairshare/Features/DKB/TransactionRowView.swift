// Copyright (C) 2026 Patrick Schoenfeld
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

enum TransactionRowFormatting {
    private static let germanAmountFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        formatter.currencySymbol = "€"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    static func formattedShortDate(_ isoDate: String) -> String {
        let parts = isoDate.prefix(10).split(separator: "-")
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else {
            return isoDate
        }
        return "\(parts[2]).\(parts[1]).\(parts[0].suffix(2))"
    }

    static func formattedAmount(cents: Int64) -> String {
        let absAmount = Decimal(cents.magnitude) / 100
        let formatted =
            germanAmountFormatter.string(from: NSDecimalNumber(decimal: absAmount))
            ?? String(format: "%.2f €", Double(cents.magnitude) / 100)
        if cents > 0 {
            return "+\(formatted)"
        }
        if cents < 0 {
            return "−\(formatted)"
        }
        return formatted
    }

    static func bookingTypeLabel(from details: String) -> String? {
        let firstLine =
            details
            .split(whereSeparator: \.isNewline)
            .first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        guard !firstLine.isEmpty else { return nil }
        return normalizedBookingType(from: firstLine)
    }

    static func displayTitle(for item: CategorizedBooking) -> String {
        if let merchant = item.displayMerchant?.trimmingCharacters(in: .whitespacesAndNewlines),
            !merchant.isEmpty
        {
            return merchant
        }
        let lines = item.booking.details
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else {
            return "Buchung"
        }
        if normalizedBookingType(from: first) != nil, lines.count > 1 {
            return lines[1]
        }
        if let range = first.range(of: " · ") {
            let candidate = String(first[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                return candidate
            }
        }
        return first
    }

    static func subtitle(for item: CategorizedBooking) -> String {
        let date = formattedShortDate(item.booking.date)
        if let type = bookingTypeLabel(from: item.booking.details) ?? item.businessType {
            return "\(date) • \(type)"
        }
        return date
    }

    private static func normalizedBookingType(from line: String) -> String? {
        let lowered = line.lowercased()
        if lowered.contains("echtzeit") && lowered.contains("gutschrift") {
            return "Gutschrift (Echtzeit)"
        }
        if lowered.contains("echtzeit") && (lowered.contains("überweisung") || lowered.contains("ueberweisung")) {
            return "Überweisung (Echtzeit)"
        }
        if lowered.contains("kartenzahlung") || lowered.contains("visa debit") || lowered.contains("girocard")
            || lowered.contains("debitkarte")
        {
            return "Kartenzahlung"
        }
        if lowered.contains("dauerauftrag") {
            return "Dauerauftrag"
        }
        if lowered.contains("lastschrift") || lowered.contains("abbuchung") {
            return "Lastschrift"
        }
        if lowered.contains("gutschrift") || lowered.hasPrefix("lohn, gehalt") || lowered.hasPrefix("gehalt") {
            return "Gutschrift"
        }
        if lowered.contains("überweisung") || lowered.contains("ueberweisung") {
            return "Überweisung"
        }
        if lowered.contains("bargeldauszahlung") || lowered.contains("geldautomat") {
            return "Bargeldauszahlung"
        }
        if lowered.hasPrefix("abschluss") || lowered.contains("entgeltabrechnung") || lowered.contains("kontoführung") {
            return "Entgelt"
        }
        return nil
    }
}

struct TransactionRowView: View {
    let item: CategorizedBooking
    let categories: [CategoryResponse]
    let budgets: [BudgetItemResponse]
    let topSuggestion: CategorySuggestion?
    let isSelecting: Bool
    let isSelected: Bool

    private var isIgnored: Bool {
        item.resolution?.assignment.isIgnored == true
    }

    private var isCredit: Bool {
        item.booking.cents > 0
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if isSelecting {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }

            TransactionLeadingIcon(
                businessType: item.businessType,
                isCredit: isCredit,
                isIgnored: isIgnored
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(TransactionRowFormatting.displayTitle(for: item))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isIgnored ? .secondary : .primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 4)

                    amountView
                }

                Text(TransactionRowFormatting.subtitle(for: item))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let person = item.personHint {
                    Label(person, systemImage: "person.circle").font(.caption).foregroundStyle(.secondary)
                }
                if let hint = item.recognitionSuggestion, !isSelecting {
                    Label(
                        "Vorschlag: " + [hint.name, hint.type].compactMap { $0 }.joined(separator: " · "),
                        systemImage: "sparkles"
                    )
                    .font(.caption).foregroundStyle(.indigo).lineLimit(2)
                    Text("Zum Prüfen nach links wischen").font(.caption2).foregroundStyle(.secondary)
                }
                statusBadge
                    .padding(.top, 2)
            }
            .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                dimensions[.leading]
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var amountView: some View {
        let formatted = TransactionRowFormatting.formattedAmount(cents: item.booking.cents)
        if isCredit {
            Text(formatted)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(isIgnored ? Color.secondary : Color.teal)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    (isIgnored ? Color.secondary : Color.teal).opacity(0.16),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .fixedSize()
        } else {
            Text(formatted)
                .font(.body.weight(.medium).monospacedDigit())
                .foregroundStyle(isIgnored ? .secondary : .primary)
                .fixedSize()
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let resolution = item.resolution {
            let labelText = resolution.assignment.displayName(
                using: categories,
                budgetItems: budgets
            )
            Label(
                labelText,
                systemImage: isIgnored ? "eye.slash" : (resolution.assignment.isBudgetItem ? "bookmark.fill" : "tag.fill")
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(isIgnored ? Color.secondary : Color.green)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(
                (isIgnored ? Color.secondary : Color.green).opacity(0.14),
                in: Capsule()
            )
        } else if let topSuggestion {
            let suggestionTitle = topSuggestion.assignment.displayName(
                using: categories,
                budgetItems: budgets
            )
            Label("Vorschlag: \(suggestionTitle)", systemImage: "sparkles")
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.indigo)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color.indigo.opacity(0.12), in: Capsule())
        } else {
            Label("Kategorisieren", systemImage: "tag")
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color.orange.opacity(0.12), in: Capsule())
        }
    }
}

private struct TransactionLeadingIcon: View {
    let businessType: String?
    let isCredit: Bool
    let isIgnored: Bool

    var body: some View {
        if let style = iconStyle(for: businessType) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((isIgnored ? Color.secondary : style.tint).opacity(0.15))
                Image(systemName: style.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isIgnored ? Color.secondary : style.tint)
            }
            .frame(width: 34, height: 34)
        } else {
            Image(systemName: isCredit ? "tray.and.arrow.down" : "arrow.up.forward.square")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
        }
    }

    private func iconStyle(for businessType: String?) -> (symbol: String, tint: Color)? {
        guard let raw = businessType?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let type = raw.lowercased()
        if type.contains("supermarkt") || type.contains("lebensmittel") || type.contains("feinkost")
            || type.contains("hofladen") || type.contains("kochbox")
        {
            return ("cart.fill", .blue)
        }
        if type.contains("getränk") {
            return ("wineglass.fill", .teal)
        }
        if type.contains("bäckerei") {
            return ("birthday.cake.fill", .orange)
        }
        if type.contains("café") || type.contains("cafe") || type.contains("rösterei") {
            return ("cup.and.saucer.fill", .brown)
        }
        if type.contains("restaurant") || type.contains("gastronomie") {
            return ("fork.knife", .orange)
        }
        return serviceIcon(type)
    }

    private func serviceIcon(_ type: String) -> (symbol: String, tint: Color)? {
        if type.contains("apotheke") || type.contains("krankenkasse") || type.contains("arzt")
            || type.contains("optiker") || type.contains("hörakustik")
        {
            return ("cross.case.fill", .red)
        }
        if type.contains("drogerie") || type.contains("kosmetik") {
            return ("sparkles", .pink)
        }
        return travelIcon(type)
    }

    private func travelIcon(_ type: String) -> (symbol: String, tint: Color)? {
        if type.contains("tankstelle") || type.contains("raststätte") || type.contains("ladestation") {
            return ("fuelpump.fill", .yellow)
        }
        if type.contains("bus") || type.contains("bahn") {
            return ("tram.fill", .blue)
        }
        if type == "parken" { return ("parkingsign.circle.fill", .blue) }
        if type.contains("mobilität") || type.contains("carsharing")
            || type.contains("auto")
        {
            return ("car.fill", .blue)
        }
        if type.contains("flug") || type.contains("reise") || type.contains("unterkunft") {
            return ("airplane", .cyan)
        }
        return leisureIcon(type)
    }

    private func leisureIcon(_ type: String) -> (symbol: String, tint: Color)? {
        if type.contains("streaming") || type.contains("kino") || type.contains("gaming")
            || type.contains("rundfunk")
        {
            return ("play.rectangle.fill", .red)
        }
        if type.contains("versicherung") {
            return ("shield.fill", .indigo)
        }
        if type.contains("behörde") || type.contains("kommune") || type.contains("steuer")
            || type.contains("kita") || type.contains("finanz")
        {
            return ("building.columns.fill", .gray)
        }
        if type.contains("energie") {
            return ("bolt.fill", .yellow)
        }
        if type.contains("wohnen") {
            return ("house.fill", .teal)
        }
        if type.contains("telefon") || type.contains("internet") || type.contains("hosting")
            || type.contains("digital") || type.contains("elektronik")
        {
            return ("laptopcomputer", .blue)
        }
        return shoppingIcon(type)
    }

    private func shoppingIcon(_ type: String) -> (symbol: String, tint: Color)? {
        if type.contains("fitness") {
            return ("figure.run", .mint)
        }
        if type.contains("freizeit") || type.contains("museum") {
            return ("ticket.fill", .purple)
        }
        if type.contains("tier") {
            return ("pawprint.fill", .brown)
        }
        if type.contains("mode") || type.contains("handel") || type.contains("einrichtung")
            || type.contains("baumarkt") || type.contains("spielwaren") || type.contains("buch")
            || type.contains("bastel") || type.contains("baby") || type.contains("garten")
            || type.contains("post") || type.contains("kinderbedarf") || type.contains("secondhand")
        {
            return ("bag.fill", .purple)
        }
        return ("storefront.fill", .accentColor)
    }
}

struct BookingDisclosureRow: View {
    let item: CategorizedBooking

    var body: some View {
        DisclosureGroup {
            Text(verbatim: item.booking.details)
                .font(.subheadline)
                .textSelection(.enabled)
        } label: {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: TransactionRowFormatting.displayTitle(for: item))
                    Text(verbatim: TransactionRowFormatting.subtitle(for: item))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(verbatim: TransactionRowFormatting.formattedAmount(cents: item.booking.cents))
                    .monospacedDigit()
                    .foregroundStyle(item.booking.cents > 0 ? Color.accentColor : .primary)
                    .fixedSize()
            }
        }
    }
}
