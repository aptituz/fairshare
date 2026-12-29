// Copyright (C) 2026 Patrick Schoenfeld
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI
import UserNotifications
import UniformTypeIdentifiers

private enum TransactionFilter: String, CaseIterable, Identifiable {
    case open
    case categorized
    case ignored
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .open: return "Unkategorisiert"
        case .categorized: return "Kategorisiert"
        case .ignored: return "Ignoriert"
        case .all: return "Alle"
        }
    }
}

struct DKBImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    private var library: StatementLibrary {
        StatementLibrary(root: URL.applicationSupportDirectory.appending(path: "DKB"), scope: key)
    }
    @State private var activeFile: URL?
    @State private var sources: [StatementLibrary.Source] = []
    @State private var choice: StatementChoice?
    @State private var previousFile: URL?
    @State private var personalBudgets: [Int64: [BudgetItemResponse]] = [:]
    private var file: URL { activeFile ?? library.original }
    private var rulesFile: URL { library.rules(file) }
    private var destination: StatementDestination { profile.destination ?? .shared }
    private var destinationName: String { destination.name(store.persons, store.bankAccounts) ?? "Konto nicht verfügbar" }
    private var owner: Int64? { destination.owner(store.bankAccounts) }
    private var destinationAvailable: Bool { destination.name(store.persons, store.bankAccounts) != nil }
    private var ownerName: String { destinationAvailable ? store.personName(for: owner) : "Konto nicht verfügbar" }
    private var budgets: [BudgetItemResponse] {
        guard destinationAvailable else { return [] }
        if let owner { return personalBudgets[owner] ?? [] }
        return store.sharedBudgetItems
    }
    let key: String
    let sharedSheet: Bool
    @State private var shared = false
    @State private var notify = false
    @State private var requesting = false
    @State private var denied = false
    @State private var picking = false
    @State private var loading = false
    @State private var ledger: DKBLedger?
    @State private var preview: DKBLedger?
    @State private var profile = CategorizationProfile()
    @State private var filter: TransactionFilter = .all
    @State private var isSelecting = false
    @State private var selectedKeys: Set<String> = []
    @State private var sheetPayload: CategorizationSheetPayload?
    @State private var newBudgetItemType: BudgetItemType?
    @State private var skipped = 0
    @State private var message: String?
    @State private var deleting = false

    init(auth: AuthStore, store: BudgetStore, sharedSheet: Bool = false) {
        self.store = store
        self.sharedSheet = sharedSheet
        key = StatementInbox.scope(server: auth.serverConfig.baseURLString, username: auth.currentUser?.username ?? "")
    }

    @State private var baseline = CategorizationProfile()
    @State private var undo: CategorizationProfile?
    @State private var allItems: [CategorizedBooking] = []
    @State private var month = ""
    @State private var query = ""
    @State private var settings = false
    #if DEBUG
    @State private var training = false
    #endif
    @State private var editing: CategorizedBooking?
    @State private var matches: [UUID: [DKBBooking]] = [:]
    @State private var decisions: [UUID: Bool] = [:]
    @State private var history = AssignmentHistory()
    @Environment(\.scenePhase) private var scenePhase
    @State private var syncIssue: String?
    @State private var deletingRemote = false
    @State private var ruleSyncTask: Task<Void, Never>?
    @State private var pendingAccountName: String?
    @State private var savingDraft = false
    @State private var creatingAccount = false

    private var reviewPending: Bool { !matches.isEmpty }
    private var newKeys: Set<String> {
        Set(preview?.bookings.compactMap { $0.ledgerID?.uuidString } ?? [])
    }

    private func refresh() {
        let bookings = (ledger?.bookings ?? []) + (preview?.bookings ?? [])
        allItems = TransactionCategorizer.evaluate(
            bookings: bookings, profile: profile, categories: store.categories, budgets: budgets,
            persons: store.persons, accounts: store.bankAccounts)
        history = AssignmentHistory(allItems)
    }

    private var evaluatedItems: [CategorizedBooking] {
        let keys = newKeys
        return allItems.filter { item in
            (preview == nil || keys.contains(item.key)) && (month.isEmpty || item.booking.date.hasPrefix(month))
                && (query.isEmpty
                    || [
                        item.displayMerchant, item.businessType, item.personHint, item.booking.details, item.booking.date,
                        String(format: "%.2f", Double(item.booking.cents) / 100),
                    ]
                    .compactMap { $0 }.contains { $0.localizedCaseInsensitiveContains(query.replacingOccurrences(of: ",", with: ".")) })
        }
    }

    private func filteredItems(from items: [CategorizedBooking]) -> [CategorizedBooking] {
        switch filter {
        case .open:
            return items.filter { $0.resolution == nil }
        case .categorized:
            return items.filter { $0.resolution != nil && !($0.resolution?.assignment.isIgnored ?? false) }
        case .ignored:
            return items.filter { $0.resolution?.assignment.isIgnored == true }
        case .all:
            return items
        }
    }

    private func count(for filter: TransactionFilter, in items: [CategorizedBooking]) -> Int {
        switch filter {
        case .open:
            return items.filter { $0.resolution == nil }.count
        case .categorized:
            return items.filter { $0.resolution != nil && !($0.resolution?.assignment.isIgnored ?? false) }.count
        case .ignored:
            return items.filter { $0.resolution?.assignment.isIgnored == true }.count
        case .all:
            return items.count
        }
    }

    var body: some View {
        let items = evaluatedItems
        let visibleItems = filteredItems(from: items)
        let selectedItems = visibleItems.filter { selectedKeys.contains($0.key) }
        List {
            if let message { Text(message).foregroundStyle(.secondary) }
            if loading { ProgressView() }
            if ledger == nil && preview == nil && !shared {
                ContentUnavailableView {
                    Label("Noch keine Umsätze", systemImage: "doc.text")
                } description: {
                    Text("Wähle einen DKB-Auszug (PDF oder CSV). Nach dem Einlesen wählst du das Konto.")
                } actions: {
                    Button("Auszug auswählen") { picking = true }.disabled(loading)
                }
            }
            if preview == nil, !sources.isEmpty, !isSelecting {
                Menu {
                    ForEach(sources) { source in
                        let name = source.destination.name(store.persons, store.bankAccounts) ?? "Konto nicht verfügbar"
                        Button {
                            do { try activate(source.id) } catch { message = error.localizedDescription }
                        } label: {
                            Label(name + " · " + source.label, systemImage: file == source.id ? "checkmark" : "building.columns")
                        }
                    }
                } label: {
                    LabeledContent("Konto", value: destinationName + " · " + (ledger?.accountLabel ?? "Auswählen"))
                }
            }
            if preview == nil, ledger != nil, !isSelecting {
                if let syncIssue {
                    Button {
                        Task {
                            if !store.supportsBankAccounts { await store.loadReferenceData() }
                            scheduleBackgroundRuleSync()
                        }
                    } label: {
                        Label(syncIssue + " · Erneut versuchen", systemImage: "arrow.triangle.2.circlepath")
                            .font(.footnote)
                    }
                }
                Picker("Monat", selection: $month) {
                    Text("Alle Monate").tag("")
                    ForEach(Array(Set(allItems.map { String($0.booking.date.prefix(7)) })).sorted(by: >), id: \.self) { value in
                        if let date = YearMonth(apiString: value) {
                            Text(verbatim: date.displayTitle).tag(value)
                        }
                    }
                }
                if destinationAvailable, let date = YearMonth(apiString: month) {
                    NavigationLink("Soll / Ist · \(ownerName)") {
                        SpendingComparisonView(
                            store: store, owner: owner, budgets: budgets, month: date,
                            items: allItems.filter { $0.booking.date.hasPrefix(month) })
                    }
                }
                if let ledger, needsBankAccountCreation(iban: ledger.iban) {
                    Button {
                        scheduleBackgroundRuleSync(link: true)
                    } label: {
                        Label(
                            creatingAccount ? "Bankkonto wird angelegt…" : "Bankkonto für diese IBAN anlegen",
                            systemImage: "building.columns.fill"
                        )
                    }
                    .disabled(creatingAccount)
                }
            }
            if shared && preview == nil {
                Button("Geteilten Auszug verwerfen", role: .destructive) {
                    do { try finishShare() } catch { message = error.localizedDescription }
                }
            }
            if let preview {
                Section("\(destinationName) · \(preview.accountLabel)") {
                    Text("\(preview.bookings.count) zur Prüfung · \(skipped) bereits vorhanden")
                    Text("Zuordnungen und Regeln werden erst beim Speichern übernommen.").font(.caption)
                    if !isSelecting {
                        if !matches.isEmpty {
                            Text("Mögliche Duplikate: \(matches.count)")
                        }
                        Button(savingDraft ? "Wird gespeichert…" : "Umsätze speichern") {
                            Task { await save(preview) }
                        }
                        .disabled(
                            !destinationAvailable
                                || reviewPending
                                || savingDraft
                                || (preview.bookings.isEmpty
                                    && ledger?.profile?.destination == profile.destination
                                    && !needsBankAccountCreation(iban: preview.iban))
                        )
                        Button("Abbrechen", role: .cancel) { cancelDraft() }
                            .disabled(savingDraft)
                    } else {
                        selectionControls(visibleItems: visibleItems)
                    }
                }
                if reviewPending {
                    Section("Mögliche Duplikate · gleicher Tag und Betrag") {
                        Button("Auswahl übernehmen (\(decisions.count)/\(matches.count))") { applyDecisions() }
                            .disabled(decisions.count != matches.count)
                        ForEach(preview.bookings.indices, id: \.self) { i in
                            let row = preview.bookings[i]
                            if let id = row.ledgerID, let existing = matches[id] {
                                DuplicateRow(row: row, existing: existing, decision: $decisions[id])
                            }
                        }
                    }
                } else {
                    Section {
                        rows(visibleItems, allItems: allItems)
                    } header: {
                        Text("Vorschau")
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .textCase(nil)
                    }
                }
            } else if ledger != nil {
                if isSelecting {
                    Section {
                        selectionControls(visibleItems: visibleItems)
                    }
                }
                if visibleItems.isEmpty {
                    emptyFilterSection
                } else {
                    groupedTransactionSections(visibleItems, allItems: allItems)
                }
            }
        }
        .searchable(text: $query, prompt: "Händler, Buchungstext oder Betrag")
        .onChange(of: query) { _, _ in exitSelectionMode() }
        .onChange(of: month) { _, _ in exitSelectionMode() }
        .sheet(isPresented: $settings) {
            NavigationStack {
                Form {
                    Toggle(
                        "Mitteilung nach dem Teilen",
                        isOn: Binding(
                            get: { notify },
                            set: { enabled in
                                requesting = true
                                Task { await updateNotifications(enabled) }
                            }
                        )
                    ).disabled(requesting)
                    if denied, let settings = URL(string: UIApplication.openSettingsURLString) {
                        Link("Mitteilungen in Einstellungen erlauben", destination: settings)
                    }
                    NavigationLink {
                        CategorizationRulesView(
                            profile: $profile,
                            categories: store.categories,
                            budgetItems: budgets,
                            onSave: saveProfile
                        )
                    } label: {
                        HStack {
                            Label("Kategorisierungsregeln", systemImage: "slider.horizontal.3")
                            Spacer()
                            Text("\(profile.ruleCount)")
                                .foregroundStyle(.secondary)
                        }
                    }
                    NavigationLink {
                        LearnedMerchantsView(profile: $profile, save: saveProfile)
                    } label: {
                        Label("Gelernte Händler und Branchen", systemImage: "sparkles")
                        Spacer()
                        Text(String(profile.corrections?.count ?? 0)).foregroundStyle(.secondary)
                    }
                    if ledger != nil || profile != CategorizationProfile() {
                        Section("Lokale Daten") {
                            Button("Umsätze löschen …", role: .destructive) { deleting = true }
                                .confirmationDialog("Lokale Daten löschen?", isPresented: $deleting, titleVisibility: .visible) {
                                    if ledger != nil {
                                        Button("Nur Umsätze löschen", role: .destructive) { resetLocalData(keepRules: true) }
                                    }
                                    Button("Umsätze und Regeln nur lokal löschen", role: .destructive) { resetLocalData(keepRules: false) }
                                    if let id = linkedAccountID {
                                        Button("Umsätze lokal und Regeln auf allen Geräten löschen", role: .destructive) {
                                            deleteEverywhere(id)
                                        }
                                    }
                                    Button("Abbrechen", role: .cancel) {}
                                } message: {
                                    Text(
                                        "Alle \(ledger?.bookings.count ?? 0) Umsätze aller Monate und ihre Einzelzuordnungen werden gelöscht. „Nur Umsätze“ behält Regeln und Händlerkorrekturen. Lokal gelöschte Regeln werden bei erneuter Synchronisierung wieder geladen. Die Löschung auf allen Geräten betrifft alle synchronisierbaren Regeln dieses Kontos. Dein Budget bleibt unverändert."
                                    )
                                }
                        }
                    }
                }
                .navigationTitle("Umsätze verwalten")
                .toolbar { Button("Fertig") { settings = false } }
            }
        }
        #if DEBUG
        .sheet(isPresented: $training) {
            MerchantTrainingView(
                items: allItems, examples: profile.examples, queue: MerchantReviewQueue(allItems, profile: profile),
                account: destinationName
            ) { edits in
                profile.record(edits, items: allItems)
                let corrections = profile.corrections
                saveProfile()
                return profile.corrections == corrections
            }
        }
        #endif
        .sheet(item: $editing) { item in
            MerchantEditor(item: item, allItems: allItems, profile: profile) { correction in
                let key = TransactionCategorizer.correctionKey(item.booking)
                #if DEBUG
                if let correction {
                    profile.record([key: correction], items: allItems)
                } else {
                    profile.corrections?.removeValue(forKey: key)
                }
                #else
                if profile.corrections == nil { profile.corrections = [:] }
                profile.corrections?[key] = correction
                #endif
                saveProfile()
            }
        }
        .navigationTitle(isSelecting ? "\(selectedItems.count) ausgewählt" : "Umsätze")
        .toolbar {
            if !isSelecting && preview == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        picking = true
                    } label: {
                        Label("Importieren", systemImage: "square.and.arrow.down")
                    }
                    .disabled(loading || shared)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        #if DEBUG
                        if !allItems.isEmpty {
                            Button("Händler anlernen", systemImage: "sparkles") { training = true }
                        }
                        #endif
                        Button("Verwalten und Regeln") { settings = true }
                        Divider()
                        if destinationAvailable {
                            Button {
                                newBudgetItemType = .expense
                            } label: {
                                Label("Neue Ausgabe (\(ownerName))", systemImage: "minus.circle")
                            }
                            Button {
                                newBudgetItemType = .income
                            } label: {
                                Label("Neue Einnahme (\(ownerName))", systemImage: "plus.circle")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Umsatzoptionen")
                }
            }
            if destinationAvailable && !items.isEmpty && !reviewPending {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isSelecting ? "Fertig" : "Auswählen") {
                        if isSelecting {
                            exitSelectionMode()
                        } else {
                            isSelecting = true
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !items.isEmpty && !reviewPending {
                pinnedFilterBar(items: items)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if isSelecting {
                selectionActionBar(selectedItems: selectedItems)
            } else if let undo {
                Button("Letzte Änderung rückgängig") {
                    profile.restoreEdits(from: undo)
                    saveProfile()
                    self.undo = nil
                }
                .padding().frame(maxWidth: .infinity).background(.bar)
            }
        }
        .disabled(deletingRemote)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { scheduleBackgroundRuleSync() }
        }
        .task(id: syncIssue) {
            guard syncIssue != nil else { return }
            // Retry while the statement screen is visible. The persisted intent also survives restart.
            for delay in [10, 30, 120] {
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                guard scenePhase == .active, preview == nil, !deletingRemote else { return }
                if !store.supportsBankAccounts { await store.loadReferenceData() }
                guard !Task.isCancelled else { return }
                if store.supportsBankAccounts {
                    scheduleBackgroundRuleSync()
                    await ruleSyncTask?.value
                    if syncIssue == nil { return }
                }
            }
        }
        .onChange(of: store.persons) { _, _ in refresh() }
        .onChange(of: store.bankAccounts) { _, _ in refresh() }
        .onChange(of: store.categories) { _, _ in refresh() }
        .onChange(of: budgets) { _, _ in refresh() }
        .task(id: owner) { await reloadPersonalBudgets() }
        .task {
            if store.categories.isEmpty || store.persons.isEmpty || store.bankAccounts.isEmpty {
                await store.loadReferenceData()
            }
            if store.sharedBudgetItems.isEmpty {
                await store.loadSharedBudgetItems()
            }
            scheduleBackgroundRuleSync()
        }
        .onAppear {
            notify = StatementInbox.notificationsEnabled(key)
            do {
                guard preview == nil, choice == nil else { return }
                try library.migrateOriginal()
                sources = try library.sources()
                let current = sources.first(where: { $0.id == file })?.id ?? sources.first?.id ?? library.original
                if current != activeFile || (try? DKBLedger.load(current))?.revision != ledger?.revision {
                    try activate(current)
                }
                if let statement = try StatementInbox.pending(key) {
                    StatementInbox.clearNotification()
                    shared = true
                    try choose(statement)
                }
            } catch { message = error.localizedDescription }
        }
        .sheet(item: $choice) { selection in
            StatementDestinationPicker(store: store, choice: selection) {
                choice = nil
                if shared { do { try finishShare() } catch { message = error.localizedDescription } }
            } confirm: { target, accountName in
                choice = nil
                do {
                    try prepare(selection.statement, target: target, accountName: accountName)
                } catch { message = error.localizedDescription }
            }
        }
        .sheet(item: $sheetPayload, onDismiss: { Task { await reloadPersonalBudgets() } }) { payload in
            TransactionCategorizationSheet(
                store: store,
                owner: owner, budgets: budgets,
                items: payload.items,
                selectionOnly: payload.selectionOnly,
                allItems: allItems,
                newKeys: newKeys,
                profile: profile,
                onAssignSingle: { item, assignment, scope in
                    TransactionCategorizer.apply(
                        assignment: assignment,
                        scope: scope,
                        to: item,
                        in: &profile
                    )
                    saveProfile()
                },
                onAssignMultiple: { selected, assignment in
                    TransactionCategorizer.apply(
                        assignment: assignment,
                        to: selected,
                        in: &profile
                    )
                    saveProfile()
                    exitSelectionMode()
                },
                onClearOverrides: { selected in
                    TransactionCategorizer.clearOverrides(for: selected, in: &profile)
                    saveProfile()
                    if payload.selectionOnly { exitSelectionMode() }
                }
            )
        }
        .sheet(
            isPresented: Binding(
                get: { newBudgetItemType != nil },
                set: { if !$0 { newBudgetItemType = nil } }
            ), onDismiss: { Task { await reloadPersonalBudgets() } }
        ) {
            if let type = newBudgetItemType {
                BudgetItemFormSheet(
                    store: store,
                    type: type,
                    fixedPersonId: owner,
                    editingItem: nil
                )
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf, .commaSeparatedText]) { result in
            Task { @MainActor in
                loading = true
                message = nil
                defer { loading = false }
                do {
                    let url = try result.get()
                    let statement = try await Task.detached { try DKBStatement.read(url) }.value
                    try choose(statement)
                } catch { message = error.localizedDescription }
            }
        }
    }

    private var linkedAccountID: Int64? {
        guard store.supportsBankAccounts, let ledger else { return nil }
        return ClassificationRuleSync.resolveBankAccountId(
            ledgerIBAN: ledger.iban, destination: destination, accounts: store.bankAccounts
        )
    }

    private func deleteEverywhere(_ id: Int64) {
        deletingRemote = true
        let previous = ruleSyncTask
        previous?.cancel()
        Task {
            defer { deletingRemote = false }
            await previous?.value
            do {
                try await store.deleteStatementRules(accountId: id)
                resetLocalData(keepRules: false)
            } catch {
                message = "Löschen nicht abgeschlossen. Bitte erneut versuchen."
            }
        }
    }

    private func resetLocalData(keepRules: Bool) {
        ruleSyncTask?.cancel()
        settings = false
        do {
            profile = try DKBLedger.reset(ledger, file: file, rulesFile: rulesFile, keepRules: keepRules)
            ledger = nil
            sources = try library.sources()
            if let next = sources.first { try activate(next.id) }
            baseline = profile
            undo = nil
            month = ""
            query = ""
            filter = .all
            exitSelectionMode()
            refresh()
            message = keepRules ? "Umsätze gelöscht. Regeln bleiben erhalten." : "Umsätze und Regeln gelöscht."
        } catch { message = error.localizedDescription }
    }

    private func exitSelectionMode() {
        isSelecting = false
        selectedKeys.removeAll()
    }

    private func selectionControls(visibleItems: [CategorizedBooking]) -> some View {
        let visibleKeySet = Set(visibleItems.map(\.key))
        let allVisibleSelected = !visibleItems.isEmpty && visibleKeySet.isSubset(of: selectedKeys)
        return HStack {
            Button(allVisibleSelected ? "Auswahl aufheben" : "Alle sichtbaren auswählen (\(visibleItems.count))") {
                if allVisibleSelected {
                    selectedKeys.subtract(visibleKeySet)
                } else {
                    selectedKeys.formUnion(visibleKeySet)
                }
            }
            .disabled(visibleItems.isEmpty)
            Spacer()
            if !selectedKeys.isEmpty {
                Button("Leeren", role: .destructive) {
                    selectedKeys.removeAll()
                }
            }
        }
        .buttonStyle(.borderless)
    }

    private func selectionActionBar(selectedItems: [CategorizedBooking]) -> some View {
        let totalCents = selectedItems.reduce(Int64(0)) { $0 + $1.booking.cents }
        return VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(selectedItems.count) ausgewählt")
                        .font(.subheadline.weight(.semibold))
                    if !selectedItems.isEmpty {
                        Text(Decimal(totalCents) / 100, format: .currency(code: "EUR"))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    TransactionCategorizer.apply(assignment: .ignored, to: selectedItems, in: &profile)
                    saveProfile()
                    exitSelectionMode()
                } label: {
                    Label("Ignorieren", systemImage: "eye.slash")
                }
                .buttonStyle(.bordered)
                .disabled(selectedItems.isEmpty)

                Button {
                    sheetPayload = CategorizationSheetPayload(items: selectedItems, selectionOnly: true)
                } label: {
                    Text("Zuweisen…")
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedItems.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }

    private var emptyFilterSection: some View {
        Section {
            if filter == .open {
                Label("Alle Buchungen sind kategorisiert.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Text("Keine Buchungen in diesem Filter.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func pinnedFilterBar(items: [CategorizedBooking]) -> some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TransactionFilter.allCases) { option in
                        let isSelected = filter == option
                        Button {
                            exitSelectionMode()
                            filter = option
                        } label: {
                            Text("\(option.title) (\(count(for: option, in: items)))")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .background(
                                    isSelected ? Color.accentColor : Color(.secondarySystemFill),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(.bar)
            Divider()
        }
    }

    private func saveProfile() {
        do {
            if preview == nil {
                if ledger != nil {
                    ledger = try DKBLedger.commit(ledger, draft: nil, profile: profile, file: file)
                } else {
                    try profile.save(rulesFile)
                }
            }
            undo = baseline
            baseline = profile
            refresh()
            if preview == nil {
                scheduleBackgroundRuleSync()
            }
        } catch {
            profile = baseline
            message = error.localizedDescription
        }
    }

    private func linkAccount(_ current: DKBLedger, targetFile: URL) async throws -> Bool {
        creatingAccount = true
        defer { creatingAccount = false }
        guard
            let account = try await store.ensureBankAccount(
                iban: current.iban, destination: destination, preferredName: profile.pendingBankAccountName,
                startDate: earliestDate(from: current.bookings)
            ), let id = account.id
        else { throw DKBStatement.Failure.account }
        guard !Task.isCancelled, targetFile == file, current.revision == ledger?.revision, preview == nil else { return false }
        var linked = profile
        linked.destination = .bankAccount(id)
        linked.pendingBankAccountLink = nil
        linked.pendingBankAccountName = nil
        ledger = try DKBLedger.commit(current, draft: nil, profile: linked, file: file)
        profile = linked
        baseline = linked
        sources = try library.sources()
        refresh()
        return true
    }

    private func scheduleBackgroundRuleSync(link: Bool = false) {
        guard preview == nil, !deletingRemote, let current = ledger else { return }
        guard store.supportsBankAccounts else {
            if profile.pendingBankAccountLink == true { syncIssue = "Bankkonto noch nicht verknüpft" }
            return
        }
        let targetFile = file
        let previous = ruleSyncTask
        previous?.cancel()
        ruleSyncTask = Task {
            await previous?.value
            guard !Task.isCancelled, targetFile == file, current.revision == ledger?.revision, preview == nil else { return }
            do {
                let exactID = linkedAccountID
                let needsRebind = exactID.map { destination != .bankAccount($0) } ?? false
                if link || profile.pendingBankAccountLink == true || needsRebind {
                    guard try await linkAccount(current, targetFile: targetFile) else { return }
                }
                try await syncLinkedRules(targetFile: targetFile)
            } catch {
                if !Task.isCancelled && targetFile == file { syncIssue = "Synchronisierung ausstehend" }
            }
        }
    }

    private func syncLinkedRules(targetFile: URL) async throws {
        guard let accountId = linkedAccountID else { return }
        let baseRevision = ledger?.revision
        let baseProfile = profile
        let result = await store.syncClassificationRules(accountId: accountId, profile: baseProfile, budgets: budgets)
        guard !Task.isCancelled, targetFile == file, ledger?.revision == baseRevision,
            preview == nil, profile == baseProfile
        else { return }
        syncIssue = result.failed ? "Regeln nicht vollständig synchronisiert" : nil
        if result.conflict { message = "Bei gleichzeitigen Änderungen wurde die Serverversion übernommen." }
        guard result.profile != baseProfile else { return }
        ledger = try DKBLedger.commit(ledger, draft: nil, profile: result.profile, file: file)
        profile = result.profile
        baseline = profile
        refresh()
    }

    private func updateNotifications(_ enabled: Bool) async {
        defer { requesting = false }
        do {
            if enabled {
                let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
                denied = !allowed
                guard allowed else { return }
            }
            try StatementInbox.setNotifications(enabled, scope: key)
            notify = enabled
        } catch { message = error.localizedDescription }
    }

    private func reloadPersonalBudgets() async {
        guard let owner else { return }
        do { personalBudgets[owner] = try await store.statementBudgetItems(for: owner) } catch {
            if !Task.isCancelled { message = error.localizedDescription }
        }
    }

    private func activate(_ url: URL, sync: Bool = true) throws {
        ruleSyncTask?.cancel()
        syncIssue = nil
        let saved = try DKBLedger.open(url, legacyRules: library.rules(url))
        let restored = try saved?.profile ?? CategorizationProfile.load(library.rules(url))
        activeFile = url
        ledger = saved
        profile = restored
        baseline = restored
        undo = nil
        month = ""
        query = ""
        filter = .all
        exitSelectionMode()
        refresh()
        if sync { scheduleBackgroundRuleSync() }
    }

    private func choose(_ statement: DKBStatement) throws {
        let url = library.file(for: statement.iban)
        let saved = try DKBLedger.load(url)
        let remembered = try saved?.profile ?? CategorizationProfile.load(library.rules(url))
        let matchedAccount = store.bankAccounts.first {
            $0.normalizedIBAN == statement.iban.filter { !$0.isWhitespace }.uppercased()
        }
        let preselected = matchedAccount?.id.map { .bankAccount($0) } ?? remembered.destination
        choice = StatementChoice(statement: statement, previous: preselected, existing: saved != nil)
    }

    private func prepare(_ statement: DKBStatement, target: StatementDestination, accountName: String?) throws {
        previousFile = file
        try activate(library.file(for: statement.iban), sync: false)
        profile.destination = target
        pendingAccountName = accountName
        baseline = profile
        undo = nil
        let additions = try (ledger?.additions(from: statement) ?? statement.bookings).map { $0.identified() }
        skipped = statement.bookings.count - additions.count
        matches = ledger?.possibleMatches(for: additions) ?? [:]
        decisions = [:]
        month = ""
        query = ""
        filter = .all
        exitSelectionMode()
        preview = DKBLedger(iban: statement.iban, bookings: additions)
        refresh()
    }

    private func applyDecisions() {
        preview?.bookings.removeAll { row in
            guard let id = row.ledgerID else { return false }
            return decisions[id] == false
        }
        skipped += decisions.values.filter { !$0 }.count
        matches = [:]
        decisions = [:]
        refresh()
    }

    private func cancelDraft() {
        do {
            if shared { try finishShare() }
            preview = nil
            pendingAccountName = nil
            matches = [:]
            decisions = [:]
            try activate(previousFile ?? file)
            previousFile = nil
        } catch { message = error.localizedDescription }
    }

    private func finishShare() throws {
        try StatementInbox.remove(key)
        shared = false
        preview = nil
        exitSelectionMode()
        if sharedSheet { dismiss() }
    }

    @ViewBuilder
    private func groupedTransactionSections(
        _ items: [CategorizedBooking],
        allItems: [CategorizedBooking]
    ) -> some View {
        let grouped = Dictionary(grouping: items) { String($0.booking.date.prefix(7)) }
        let monthKeys = grouped.keys.sorted(by: >)
        ForEach(monthKeys, id: \.self) { monthKey in
            let sectionItems = grouped[monthKey] ?? []
            let headerTitle = YearMonth(apiString: monthKey)?.displayTitle ?? monthKey
            Section {
                rows(sectionItems, allItems: allItems)
            } header: {
                Text(headerTitle)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
            }
        }
    }

    private func rows(_ items: [CategorizedBooking], allItems: [CategorizedBooking]) -> some View {
        ForEach(items) { item in
            let isRowSelected = selectedKeys.contains(item.key)
            let topSuggestion =
                item.resolution == nil
                ? TransactionCategorizer.suggestions(
                    for: item,
                    in: allItems,
                    categories: store.categories,
                    sharedBudgetItems: budgets,
                    history: history,
                    limit: 1
                ).first
                : nil
            TransactionRowView(
                item: item,
                categories: store.categories,
                budgets: budgets,
                topSuggestion: topSuggestion,
                isSelecting: isSelecting,
                isSelected: isRowSelected
            )
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if !isSelecting {
                    Button("Händler") { editing = item }.tint(.indigo)
                }
            }
            .onTapGesture {
                if isSelecting {
                    if isRowSelected {
                        selectedKeys.remove(item.key)
                    } else {
                        selectedKeys.insert(item.key)
                    }
                } else {
                    if destinationAvailable {
                        sheetPayload = CategorizationSheetPayload(items: [item])
                    } else {
                        message = "Konto nicht verfügbar. Bitte den Auszug erneut öffnen und das Konto wählen."
                    }
                }
            }
        }
    }

    private func needsBankAccountCreation(iban: String) -> Bool {
        guard store.supportsBankAccounts else { return false }
        let normalized = iban.filter { !$0.isWhitespace }.uppercased()
        guard !normalized.isEmpty else { return false }
        return ClassificationRuleSync.resolveBankAccountId(
            ledgerIBAN: normalized,
            destination: destination,
            accounts: store.bankAccounts
        ) == nil
    }

    private func earliestDate(from bookings: [DKBBooking]) -> String {
        if let earliest = bookings.map(\.date).filter({ $0.count >= 10 }).min() {
            return String(earliest.prefix(10))
        }
        return "\(YearMonth.current().apiString)-01"
    }

    private func save(_ preview: DKBLedger) async {
        guard !reviewPending, !savingDraft else { return }
        savingDraft = true
        defer { savingDraft = false }

        do {
            let saved = try DKBLedger.saveImport(ledger, draft: preview, profile: profile, name: pendingAccountName, file: file)
            ledger = saved
            profile = saved.profile ?? profile
            self.preview = nil
            pendingAccountName = nil
            previousFile = nil
            sources = try library.sources()
            undo = nil
            baseline = profile
            query = ""
            filter = .all
            refresh()
            scheduleBackgroundRuleSync()
            if shared { try finishShare() }
        } catch { message = error.localizedDescription }
    }
}
