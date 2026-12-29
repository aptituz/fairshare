// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct CategorizationSheetPayload: Identifiable {
    let id = UUID()
    let items: [CategorizedBooking]
    var selectionOnly = false
}

struct TransactionCategorizationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore

    let selectionOnly: Bool
    let owner: Int64?
    let sharedBudgetItems: [BudgetItemResponse]
    let items: [CategorizedBooking]
    let allItems: [CategorizedBooking]
    let newKeys: Set<String>
    let profile: CategorizationProfile
    let onAssignSingle: (CategorizedBooking, CategoryAssignment, CategorizationScope) -> Void
    let onAssignMultiple: ([CategorizedBooking], CategoryAssignment) -> Void
    let onClearOverrides: ([CategorizedBooking]) -> Void

    @State private var scope: CategorizationScope
    @State private var searchText = ""
    @State private var showCreateBudgetItem = false
    @State private var pendingCreatedAssignment: CategoryAssignment?

    init(
        store: BudgetStore,
        owner: Int64?,
        budgets: [BudgetItemResponse],
        items: [CategorizedBooking],
        selectionOnly: Bool,
        allItems: [CategorizedBooking],
        newKeys: Set<String>,
        profile: CategorizationProfile,
        onAssignSingle: @escaping (CategorizedBooking, CategoryAssignment, CategorizationScope) -> Void,
        onAssignMultiple: @escaping ([CategorizedBooking], CategoryAssignment) -> Void,
        onClearOverrides: @escaping ([CategorizedBooking]) -> Void
    ) {
        self.selectionOnly = selectionOnly
        self.store = store
        self.owner = owner
        self.sharedBudgetItems = budgets
        self.items = items
        self.allItems = allItems
        self.newKeys = newKeys
        self.profile = profile
        self.onAssignSingle = onAssignSingle
        self.onAssignMultiple = onAssignMultiple
        self.onClearOverrides = onClearOverrides
        if !selectionOnly, let single = items.first, items.count == 1 {
            let initialScope: CategorizationScope
            if let resolution = single.resolution {
                switch resolution.source {
                case .manual:
                    initialScope = .singleBooking
                case .counterparty: initialScope = .counterparty
                case .account: initialScope = .account
                case .creditor: initialScope = .creditor
                case .merchantAmount:
                    initialScope = .merchantAmount
                case .merchant:
                    initialScope = single.displayMerchant != nil ? .merchant : .singleBooking
                case .businessType:
                    initialScope = single.businessType != nil ? .businessType : .singleBooking
                }
            } else {
                initialScope = TransactionCategorizer.defaultScope(
                    merchant: single.displayMerchant,
                    businessType: single.businessType
                )
            }
            _scope = State(initialValue: initialScope)
        } else {
            _scope = State(initialValue: .singleBooking)
        }
    }

    private var incomeCategories: [CategoryResponse] { store.incomeCategories }
    private var expenseCategories: [CategoryResponse] { store.expenseCategories }

    private var singleItem: CategorizedBooking? {
        !selectionOnly && items.count == 1 ? items.first : nil
    }

    private var availableScopes: [CategorizationScope] {
        guard let singleItem else { return [] }
        var scopes: [CategorizationScope] = [.singleBooking]
        if singleItem.booking.counterpartyIBAN != nil { scopes.append(.account) }
        if singleItem.booking.creditorID != nil { scopes.append(.creditor) }
        if singleItem.booking.partyName != nil { scopes.append(.counterparty) }
        if singleItem.displayMerchant != nil { scopes.append(contentsOf: [.merchantAmount, .merchant]) }
        if singleItem.businessType != nil { scopes.append(.businessType) }
        return scopes
    }

    private var totalCents: Int64 {
        items.reduce(0) { $0 + $1.booking.cents }
    }

    @State private var showOpposite = false

    private var mixedDirections: Bool {
        items.contains { $0.booking.cents < 0 } && items.contains { $0.booking.cents >= 0 }
    }

    private var isDebit: Bool {
        if let singleItem {
            return singleItem.booking.cents < 0
        }
        return totalCents <= 0
    }

    private var commonAssignment: CategoryAssignment? {
        guard let first = items.first?.resolution?.assignment else { return nil }
        return items.allSatisfy { $0.resolution?.assignment == first } ? first : nil
    }

    private var hasManualOverride: Bool {
        items.contains { $0.resolution?.source == .manual }
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var deduplicatedItems: [BudgetItemResponse] {
        TransactionCategorizer.deduplicatedSharedBudgetItems(from: sharedBudgetItems)
    }

    private func budgetItems(for category: CategoryResponse) -> [BudgetItemResponse] {
        guard let categoryId = category.id else { return [] }
        return deduplicatedItems.filter { $0.categoryId == categoryId && $0.type == category.type }
    }

    private func uncategorizedBudgetItems(for type: BudgetItemType) -> [BudgetItemResponse] {
        let validIds = Set((type == .expense ? expenseCategories : incomeCategories).compactMap(\.id))
        return deduplicatedItems.filter { item in
            guard item.type == type else { return false }
            guard let categoryId = item.categoryId else { return true }
            return !validIds.contains(categoryId)
        }
    }

    private func matchesSearch(_ text: String) -> Bool {
        trimmedSearch.isEmpty || text.localizedCaseInsensitiveContains(trimmedSearch)
    }

    @State private var pending: CategoryAssignment?
    @State private var confirming = false

    private func apply(_ assignment: CategoryAssignment) {
        pending = assignment
        confirming = true
    }

    private func confirm(_ assignment: CategoryAssignment) {
        if let singleItem {
            onAssignSingle(singleItem, assignment, scope)
        } else {
            onAssignMultiple(items, assignment)
        }
        dismiss()
    }

    private var singleItemSuggestions: [CategorySuggestion] {
        guard let singleItem else { return [] }
        return TransactionCategorizer.suggestions(
            for: singleItem,
            in: allItems,
            categories: incomeCategories + expenseCategories,
            sharedBudgetItems: sharedBudgetItems
        )
    }

    private var suggestedCategoryIdForNewItem: Int64? {
        for suggestion in singleItemSuggestions {
            switch suggestion.assignment {
            case let .category(id, _):
                return id
            case let .budgetItem(_, _, categoryId, _):
                if let categoryId { return categoryId }
            case .ignored:
                continue
            }
        }
        return nil
    }

    private var prefillNameForNewItem: String? {
        if !trimmedSearch.isEmpty { return trimmedSearch }
        return singleItem?.displayMerchant
    }

    private var prefillAmountForNewItem: Decimal? {
        guard let singleItem else { return nil }
        return Decimal(abs(singleItem.booking.cents)) / 100
    }

    private var prefillMonthForNewItem: YearMonth? {
        guard let date = singleItem?.booking.date ?? items.first?.booking.date else { return nil }
        return ISODateHelper.yearMonth(from: date)
    }

    private var prefillFrequencyForNewItem: BudgetFrequency {
        let oneTimeTypes: Set<String> = [
            "fluggesellschaft", "unterkunft", "autovermietung", "reise",
            "elektronik", "einrichtung", "mode", "spielwaren", "onlinehandel", "baumarkt",
        ]
        if let type = singleItem?.businessType,
            oneTimeTypes.contains(TransactionCategorizer.normalizedKey(type))
        {
            return .oneTime
        }
        return .monthly
    }

    var body: some View {
        NavigationStack {
            List {
                if trimmedSearch.isEmpty {
                    if let singleItem {
                        singleBookingSection(singleItem)
                    } else {
                        multipleBookingsSection
                    }
                }

                if let singleItem, availableScopes.count > 1 {
                    scopeSection(for: singleItem)
                }

                if trimmedSearch.isEmpty, !singleItemSuggestions.isEmpty {
                    Section("Vorschläge") {
                        ForEach(singleItemSuggestions) { suggestion in
                            suggestionRow(suggestion)
                        }
                    }
                }

                categoryGroupSections(
                    categories: isDebit ? expenseCategories : incomeCategories,
                    groupLabel: mixedDirections ? (isDebit ? "Ausgaben" : "Einnahmen") : nil,
                    budgetType: isDebit ? .expense : .income
                )

                if !mixedDirections {
                    Section {
                        Button {
                            withAnimation { showOpposite.toggle() }
                        } label: {
                            HStack {
                                Text("Erstattung oder Rückbuchung")
                                Spacer()
                                Image(systemName: showOpposite ? "chevron.up" : "chevron.down")
                                    .accessibilityHidden(true)
                            }
                        }
                        .accessibilityValue(showOpposite ? "Ausgeklappt" : "Eingeklappt")
                    }
                }
                if mixedDirections || showOpposite {
                    categoryGroupSections(
                        categories: isDebit ? incomeCategories : expenseCategories,
                        groupLabel: isDebit ? "Einnahmen" : "Ausgaben",
                        budgetType: isDebit ? .income : .expense
                    )
                }

                Section {
                    Button {
                        showCreateBudgetItem = true
                    } label: {
                        Label(
                            trimmedSearch.isEmpty
                                ? "Neuen Budgetposten anlegen"
                                : "„\(trimmedSearch)“ als Budgetposten anlegen",
                            systemImage: "plus.circle.fill"
                        )
                    }
                }
                if trimmedSearch.isEmpty {
                    Section("Sonstiges") {
                        Button {
                            apply(.ignored)
                        } label: {
                            HStack {
                                Label("Ignorieren / Umbuchung", systemImage: "eye.slash")
                                Spacer()
                                if commonAssignment == .ignored {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .foregroundStyle(.primary)

                        if hasManualOverride {
                            Button(role: .destructive) {
                                onClearOverrides(items)
                                dismiss()
                            } label: {
                                Label(
                                    items.count == 1
                                        ? "Manuelle Zuweisung entfernen"
                                        : "Manuelle Zuweisungen entfernen",
                                    systemImage: "arrow.uturn.backward"
                                )
                            }
                        }
                    }
                }
            }
            .confirmationDialog(
                "Zuordnung bestätigen", isPresented: $confirming, titleVisibility: .visible, presenting: pending
            ) { assignment in
                Button("Zuordnung übernehmen") { confirm(assignment) }
                Button("Abbrechen", role: .cancel) {}
            } message: { assignment in
                Text(impactText(assignment))
            }
            .searchable(
                text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Budgetposten oder Kategorie suchen"
            )
            .navigationTitle(items.count == 1 ? "Kategorisieren" : "\(items.count) Buchungen zuweisen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreateBudgetItem = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Neuen Budgetposten anlegen")
                }
            }
            .sheet(
                isPresented: $showCreateBudgetItem,
                onDismiss: {
                    if let pendingCreatedAssignment {
                        self.pendingCreatedAssignment = nil
                        apply(pendingCreatedAssignment)
                    }
                }
            ) {
                BudgetItemFormSheet(
                    store: store,
                    type: isDebit ? .expense : .income,
                    fixedPersonId: owner,
                    editingItem: nil,
                    prefillName: prefillNameForNewItem,
                    prefillAmount: prefillAmountForNewItem,
                    prefillCategoryId: suggestedCategoryIdForNewItem,
                    prefillFrequency: prefillFrequencyForNewItem,
                    prefillMonth: prefillMonthForNewItem,
                    contextNote: newKeys.isEmpty
                        ? "Du speicherst den Budgetposten für \(store.personName(for: owner)). Danach bestätigst du die Zuordnung."
                        : "Der Budgetposten wird sofort für \(store.personName(for: owner)) gespeichert und bleibt auch bei Abbruch des Imports bestehen. Die Zuordnung wird erst mit dem Import gespeichert."
                ) { created in
                    guard let stableId = created.stableCategorizationId else { return }
                    let parentName = created.categoryId.flatMap { id in
                        store.categories.first(where: { $0.id == id })?.name
                    }
                    pendingCreatedAssignment = .budgetItem(
                        id: stableId,
                        name: created.name,
                        categoryId: created.categoryId,
                        categoryName: parentName
                    )
                }
            }
        }
    }

    private func impactText(_ assignment: CategoryAssignment) -> String {
        var proposed = profile
        if let singleItem {
            TransactionCategorizer.apply(assignment: assignment, scope: scope, to: singleItem, in: &proposed)
        } else {
            TransactionCategorizer.apply(assignment: assignment, to: items, in: &proposed)
        }
        let impact = RuleImpact(
            items: allItems, newKeys: newKeys, proposed: proposed,
            categories: store.categories, budgets: sharedBudgetItems)
        let title = assignment.displayName(using: store.categories, budgetItems: deduplicatedItems)
        let selected = singleItem.map { scopeTitle(scope, item: $0) } ?? "Nur Auswahl"
        return """
            \(title) · \(selected)
            Änderungen: \(impact.saved) gespeichert, \(impact.incoming) im Import.
            Davon ersetzt: \(impact.replaced) bestehende Zuordnungen.
            """
    }

    private func singleBookingSection(_ singleItem: CategorizedBooking) -> some View {
        Section("Buchung") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(singleItem.booking.date)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Decimal(singleItem.booking.cents) / 100, format: .currency(code: "EUR"))
                        .font(.headline)
                }
                if let person = singleItem.personHint {
                    Label(person, systemImage: "person.circle").font(.subheadline)
                }
                if let merchant = singleItem.displayMerchant {
                    Text(merchant).font(.body.bold())
                }
                if let type = singleItem.businessType {
                    Text(type)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
                Text(singleItem.booking.details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
    }

    private var multipleBookingsSection: some View {
        Section("Auswahl") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(items.count) Buchungen ausgewählt")
                        .font(.body.bold())
                    Spacer()
                    Text(Decimal(totalCents) / 100, format: .currency(code: "EUR"))
                        .font(.headline.monospacedDigit())
                }
                ForEach(items.prefix(3)) { entry in
                    HStack {
                        Text(
                            entry.displayMerchant ?? entry.booking.details.split(whereSeparator: \.isNewline).first.map(String.init)
                                ?? entry.booking.date
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        Spacer()
                        Text(Decimal(entry.booking.cents) / 100, format: .currency(code: "EUR"))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                if items.count > 3 {
                    Text("+ \(items.count - 3) weitere")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func scopeSection(for singleItem: CategorizedBooking) -> some View {
        Section {
            ForEach(availableScopes) { option in
                Button {
                    scope = option
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: scope == option ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(scope == option ? Color.accentColor : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(scopeTitle(option, item: singleItem))
                                .foregroundStyle(.primary)
                            if let subtitle = scopeSubtitle(option, item: singleItem) {
                                Text(subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        } header: {
            Text("Anwenden auf")
        } footer: {
            if let merchant = singleItem.displayMerchant,
                TransactionCategorizer.reviewRecommendedMerchants.contains(
                    TransactionCategorizer.normalizedKey(merchant)
                )
            {
                Text("Gemischter Händler – standardmäßig nur für diese Buchung.")
            }
        }
    }

    @ViewBuilder
    private func categoryGroupSections(
        categories: [CategoryResponse],
        groupLabel: String?,
        budgetType: BudgetItemType
    ) -> some View {
        ForEach(categories) { category in
            if let categoryId = category.id {
                let categoryItems = budgetItems(for: category)
                let categoryMatches = matchesSearch(category.name)
                let matchingItems = categoryMatches ? categoryItems : categoryItems.filter { matchesSearch($0.name) }
                if categoryMatches || !matchingItems.isEmpty {
                    Section {
                        ForEach(matchingItems) { budgetItem in
                            if let stableId = budgetItem.stableCategorizationId {
                                budgetItemRow(
                                    budgetItem: budgetItem,
                                    stableId: stableId,
                                    categoryId: categoryId,
                                    categoryName: category.name
                                )
                            }
                        }
                        if categoryMatches {
                            categoryRow(
                                category: category,
                                categoryId: categoryId,
                                hasItems: !categoryItems.isEmpty
                            )
                        }
                    } header: {
                        if let groupLabel {
                            Text("\(groupLabel) · \(category.name)")
                        } else {
                            Text(category.name)
                        }
                    }
                }
            }
        }

        let extraItems = uncategorizedBudgetItems(for: budgetType).filter { matchesSearch($0.name) }
        if !extraItems.isEmpty {
            Section(groupLabel.map { "\($0) · Weitere Budgetposten" } ?? "Weitere Budgetposten") {
                ForEach(extraItems) { budgetItem in
                    if let stableId = budgetItem.stableCategorizationId {
                        budgetItemRow(
                            budgetItem: budgetItem,
                            stableId: stableId,
                            categoryId: nil,
                            categoryName: nil
                        )
                    }
                }
            }
        }
    }

    private func budgetItemRow(
        budgetItem: BudgetItemResponse,
        stableId: Int64,
        categoryId: Int64?,
        categoryName: String?
    ) -> some View {
        Button {
            apply(
                .budgetItem(
                    id: stableId,
                    name: budgetItem.name,
                    categoryId: categoryId,
                    categoryName: categoryName
                )
            )
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(budgetItem.name)
                        .foregroundStyle(.primary)
                    Text("\(budgetItem.monthlyAmount, format: .currency(code: "EUR")) / Monat")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if case let .budgetItem(currentId, _, _, _) = commonAssignment,
                    currentId == stableId
                {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private func categoryRow(category: CategoryResponse, categoryId: Int64, hasItems: Bool) -> some View {
        Button {
            apply(.category(id: categoryId, name: category.name))
        } label: {
            HStack {
                Label(
                    hasItems ? "Allgemein (\(category.name))" : category.name,
                    systemImage: "folder"
                )
                .foregroundStyle(hasItems ? .secondary : .primary)
                Spacer()
                if case let .category(currentId, _) = commonAssignment,
                    currentId == categoryId
                {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private func suggestionRow(_ suggestion: CategorySuggestion) -> some View {
        let allCategories = incomeCategories + expenseCategories
        let title = suggestion.assignment.displayName(using: allCategories, budgetItems: deduplicatedItems)
        let parent = suggestion.assignment.parentCategoryName(using: allCategories, budgetItems: deduplicatedItems)
        return Button {
            apply(suggestion.assignment)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(parent.map { "\($0) · \(suggestion.reason)" } ?? suggestion.reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if commonAssignment == suggestion.assignment {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private func scopeTitle(_ option: CategorizationScope, item: CategorizedBooking) -> String {
        switch option {
        case .singleBooking:
            return "Nur diese Buchung"
        case .counterparty:
            let direction = item.booking.cents > 0 ? "von" : "an"
            return "Immer " + direction + " „" + (item.booking.partyName ?? "") + "“"
        case .account: return "Immer für IBAN •••• " + String((item.booking.counterpartyIBAN ?? "").suffix(6))
        case .creditor: return "Immer für Gläubiger-ID •••• " + String((item.booking.creditorID ?? "").suffix(6))
        case .merchantAmount:
            return "Immer für " + MerchantAmountRule.title(item.displayMerchant ?? "", item.booking.cents)
        case .merchant:
            return "Immer für „\(item.displayMerchant ?? "")“"
        case .businessType:
            return "Immer für Branche „\(item.businessType ?? "")“"
        }
    }

    private func scopeSubtitle(_ option: CategorizationScope, item: CategorizedBooking) -> String? {
        let count = TransactionCategorizer.otherMatchingCount(
            for: item,
            scope: option,
            in: allItems,
            profile: profile
        )
        switch option {
        case .singleBooking:
            return nil
        case .counterparty:
            return "Name laut Auszug · Nur auf diesem Gerät · Weitere Treffer: " + String(count)
        case .businessType:
            return "Ausgabenregeln erfassen auch Gutschriften dieser Branche. Einnahmenregeln gelten nur für Gutschriften."
        case .account, .creditor, .merchantAmount, .merchant:
            if count == 0 {
                return "Merkt die Zuordnung für zukünftige Buchungen"
            } else if count == 1 {
                return "1 weitere passende Buchung gleicher Richtung"
            } else {
                return "\(count) weitere passende Buchungen gleicher Richtung"
            }
        }
    }
}

struct CategorizationRulesView: View {
    @Binding var profile: CategorizationProfile
    let categories: [CategoryResponse]
    let budgetItems: [BudgetItemResponse]
    let onSave: () -> Void

    private var sortedMerchantKeys: [String] {
        profile.merchantRules.keys.sorted {
            (profile.merchantLabels[$0] ?? $0).localizedStandardCompare(profile.merchantLabels[$1] ?? $1) == .orderedAscending
        }
    }

    private var sortedTypeKeys: [String] {
        profile.businessTypeRules.keys.sorted {
            (profile.businessTypeLabels[$0] ?? $0).localizedStandardCompare(profile.businessTypeLabels[$1] ?? $1) == .orderedAscending
        }
    }

    var body: some View {
        List {
            let amountKeys = (profile.amountRules ?? [:]).keys.sorted()
            if profile.ruleCount == 0 {
                ContentUnavailableView(
                    "Noch keine Regeln",
                    systemImage: "slider.horizontal.3",
                    description: Text("Tippe auf eine Buchung, um Händler- oder Branchen-Regeln anzulegen.")
                )
            } else {
                let parties = (profile.counterpartyRules ?? [:]).keys.sorted()
                if !parties.isEmpty {
                    Section("Gegenparteien · Nur auf diesem Gerät") {
                        ForEach(parties, id: \.self) { key in
                            if let assignment = profile.counterpartyRules?[key] {
                                let incoming = key.hasPrefix("in:")
                                let title = (incoming ? "Von " : "An ") + String(key.dropFirst(incoming ? 3 : 4))
                                ruleRow(title: title, assignment: assignment)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { profile.counterpartyRules?.removeValue(forKey: parties[index]) }
                            onSave()
                        }
                    }
                }
                let identifiers = (profile.identifierRules ?? [:]).keys.sorted()
                if !identifiers.isEmpty {
                    Section("Konten und Gläubiger") {
                        ForEach(identifiers, id: \.self) { key in
                            if let assignment = profile.identifierRules?[key] {
                                let label = key.hasPrefix("IBAN:") ? "IBAN" : "Gläubiger-ID"
                                ruleRow(title: label + " •••• " + key.suffix(6), assignment: assignment)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { profile.identifierRules?.removeValue(forKey: identifiers[index]) }
                            onSave()
                        }
                    }
                }
                if !amountKeys.isEmpty {
                    Section("Empfänger oder Absender und Betrag") {
                        ForEach(amountKeys, id: \.self) { key in
                            if let rule = profile.amountRules?[key] {
                                ruleRow(title: MerchantAmountRule.title(rule.merchant, rule.cents), assignment: rule.assignment)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { profile.amountRules?.removeValue(forKey: amountKeys[index]) }
                            onSave()
                        }
                    }
                }
                if !sortedMerchantKeys.isEmpty {
                    Section("Händler-Regeln") {
                        ForEach(sortedMerchantKeys, id: \.self) { key in
                            if let assignment = profile.merchantRules[key] {
                                ruleRow(
                                    title: profile.merchantLabels[key] ?? key,
                                    assignment: assignment
                                )
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                let key = sortedMerchantKeys[index]
                                profile.merchantRules.removeValue(forKey: key)
                                profile.merchantLabels.removeValue(forKey: key)
                            }
                            onSave()
                        }
                    }
                }

                if !sortedTypeKeys.isEmpty {
                    Section("Branchen-Regeln") {
                        ForEach(sortedTypeKeys, id: \.self) { key in
                            if let assignment = profile.businessTypeRules[key] {
                                ruleRow(
                                    title: profile.businessTypeLabels[key] ?? key,
                                    assignment: assignment
                                )
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                let key = sortedTypeKeys[index]
                                profile.businessTypeRules.removeValue(forKey: key)
                                profile.businessTypeLabels.removeValue(forKey: key)
                            }
                            onSave()
                        }
                    }
                }
            }
        }
        .navigationTitle("Regeln")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func ruleRow(title: String, assignment: CategoryAssignment) -> some View {
        HStack {
            Text(title)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(assignment.displayName(using: categories, budgetItems: budgetItems))
                    .font(.subheadline)
                    .foregroundStyle(assignment.isIgnored ? .secondary : Color.accentColor)
                if let parent = assignment.parentCategoryName(using: categories, budgetItems: budgetItems) {
                    Text(parent)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
