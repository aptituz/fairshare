// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct AssignmentHistory {
    var merchants: [String: [CategoryAssignment: Int]] = [:]
    var types: [String: [CategoryAssignment: Int]] = [:]

    init(_ items: [CategorizedBooking] = []) {
        for item in items {
            guard let assignment = item.resolution?.assignment, !assignment.isIgnored else { continue }
            if let merchant = item.displayMerchant {
                merchants[TransactionCategorizer.normalizedKey(merchant), default: [:]][assignment, default: 0] += 1
            }
            if let type = item.businessType {
                types[TransactionCategorizer.normalizedKey(type), default: [:]][assignment, default: 0] += 1
            }
        }
    }
}

struct RuleImpact {
    var saved = 0
    var incoming = 0
    var replaced = 0

    init(
        items: [CategorizedBooking], newKeys: Set<String>, proposed: CategorizationProfile,
        categories: [CategoryResponse]? = nil, budgets: [BudgetItemResponse] = []
    ) {
        let catalog = categories.map { values in
            Dictionary(uniqueKeysWithValues: values.compactMap { category in category.id.map { ($0, category) } })
        }
        for item in items {
            let next = TransactionCategorizer.resolved(item, proposed, categories: catalog, budgets: budgets)
            guard next != item.resolution else { continue }
            if newKeys.contains(item.key) { incoming += 1 } else { saved += 1 }
            if let old = item.resolution, old.assignment != next?.assignment { replaced += 1 }
        }
    }
}

struct DuplicateRow: View {
    let row: DKBBooking
    let existing: [DKBBooking]
    @Binding var decision: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(row.date)
                Spacer()
                Text(Decimal(row.cents) / 100, format: .currency(code: "EUR"))
            }.bold()
            Text("Im Auszug").font(.caption.bold())
            Text(row.details).font(.caption)
            Text("Bereits gespeichert").font(.caption.bold())
            ForEach(existing.indices, id: \.self) { Text(existing[$0].details).font(.caption) }
            Picker("Entscheidung", selection: $decision) {
                Text("Prüfen").tag(Bool?.none)
                Text("Auslassen").tag(Optional(false))
                Text("Zusätzlich").tag(Optional(true))
            }.pickerStyle(.segmented)
        }
    }
}

struct MerchantEditor: View {
    @Environment(\.dismiss) private var dismiss
    let item: CategorizedBooking
    let allItems: [CategorizedBooking]
    let profile: CategorizationProfile
    let save: (MerchantCorrection?) -> Void
    @State private var name = ""
    @State private var type = ""

    var body: some View {
        let key = TransactionCategorizer.correctionKey(item.booking)
        let count = allItems.filter { TransactionCategorizer.correctionKey($0.booking) == key }.count
        NavigationStack {
            Form {
                Text(item.booking.details).font(.caption)
                if let suggestion = item.recognitionSuggestion {
                    Section("Vorschlag auf diesem Gerät") {
                        Text([suggestion.name, suggestion.type].compactMap { $0 }.joined(separator: " · "))
                        Button("In die Felder übernehmen") {
                            name = suggestion.name
                            type = suggestion.type ?? ""
                        }
                    }
                }
                Section("Händler") {
                    TextField("Name", text: $name)
                    TextField("Branche (optional)", text: $type)
                    Menu("Branche auswählen") {
                        ForEach(Set(GermanMerchants.knownTypes.values).sorted(), id: \.self) { value in
                            Button(value) { type = value }
                        }
                    }
                }
                Section {
                    Text("Deine Angaben helfen bei künftigen Vorschlägen für dieses Konto auf diesem Gerät.")
                    Text(
                        "Gilt für \(count) Buchungen mit derselben Händlerkennung und künftige Treffer. Händler- und Branchenregeln werden neu ausgewertet."
                    )
                    if profile.corrections?[key] != nil {
                        Button("Korrektur entfernen", role: .destructive) {
                            save(nil)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Händler korrigieren")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                name = item.displayMerchant ?? ""
                type = item.businessType ?? ""
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen") {
                        let cleaned = type.trimmingCharacters(in: .whitespacesAndNewlines)
                        save(
                            MerchantCorrection(
                                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                type: cleaned.isEmpty ? nil : cleaned))
                        dismiss()
                    }.disabled(key.isEmpty || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct LearnedMerchantsView: View {
    @Binding var profile: CategorizationProfile
    let save: () -> Void
    @State private var reset = false

    var body: some View {
        let edits = profile.corrections ?? [:]
        let keys = edits.keys.sorted { (edits[$0]?.name ?? "") < (edits[$1]?.name ?? "") }
        List {
            Section {
                ForEach(keys, id: \.self) { key in
                    if let edit = edits[key] {
                        VStack(alignment: .leading) {
                            Text(edit.name).bold()
                            if let type = edit.type { Text(type) }
                            Text(key).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
                .onDelete { offsets in
                    for i in offsets { profile.corrections?.removeValue(forKey: keys[i]) }
                    save()
                }
            } footer: {
                Text(
                    "Nur auf diesem Gerät und für dieses Konto. Wische bei einem Umsatz nach links und wähle „Händler“, um Name und Branche zu korrigieren."
                )
            }
            if !keys.isEmpty {
                Button("Alle Korrekturen zurücksetzen", role: .destructive) { reset = true }
                    .confirmationDialog(
                        "Alle Korrekturen für dieses Konto entfernen?", isPresented: $reset,
                        titleVisibility: .visible
                    ) {
                        Button("Zurücksetzen", role: .destructive) {
                            profile.corrections = nil
                            save()
                        }
                    } message: {
                        Text("Gespeicherte Budgetregeln bleiben erhalten und werden neu ausgewertet.")
                    }
            }
        }
        .navigationTitle("Gelernte Händler")
    }
}

#if DEBUG
struct MerchantTrainingView: View {
    @Environment(\.dismiss) private var dismiss
    let items: [CategorizedBooking]
    let examples: [MerchantExample]
    let queue: MerchantReviewQueue
    let account: String
    let save: ([String: MerchantCorrection]) -> Bool
    @State private var selected = Set<String>()
    @State private var editing: MerchantReviewQueue.Group?
    @State private var confirming = false
    @State private var failed = false

    var body: some View {
        let count = queue.groups.filter { selected.contains($0.id) && $0.ready }.reduce(0) { $0 + $1.rows.count }
        NavigationStack {
            List {
                Section {
                    ProgressView(value: Double(queue.confirmedTypes), total: Double(max(1, items.count)))
                    Text("Händler bestätigt: \(queue.confirmedNames) von \(items.count)")
                    Text("Branche bestätigt: \(queue.confirmedTypes) von \(items.count)")
                } header: {
                    Text("\(account) · Alle Monate")
                } footer: {
                    Text(
                        "Häufige und unsichere Treffer stehen oben. Tippe auf einen Eintrag, um die Umsätze zu prüfen. Mit dem Kreis wählst du vollständige Vorschläge aus."
                    )
                }
                NavigationLink("Trainingsdaten exportieren (\(examples.count))") {
                    MerchantExportView(examples: examples)
                }.disabled(examples.isEmpty)
                if queue.groups.isEmpty {
                    Label("Keine offenen Vorschläge", systemImage: "checkmark.circle")
                }
                ForEach(queue.groups) { group in
                    HStack {
                        if group.ready {
                            Button {
                                if !selected.insert(group.id).inserted { selected.remove(group.id) }
                            } label: {
                                Image(systemName: selected.contains(group.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title2).frame(width: 36, height: 44)
                            }
                            .accessibilityLabel("Auswahl für " + group.name)
                            .accessibilityValue(selected.contains(group.id) ? "Ausgewählt" : "Nicht ausgewählt")
                            .buttonStyle(.borderless)
                        }
                        Button {
                            editing = group
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(group.prefilledName.isEmpty ? "Händler prüfen" : group.prefilledName)
                                        .bold().lineLimit(2)
                                    Text(group.type ?? "Branche ergänzen").foregroundStyle(.secondary)
                                    if group.uncertain { Text("Bitte prüfen").font(.caption).foregroundStyle(.orange) }
                                }
                                Spacer()
                                Text(String(group.rows.count)).monospacedDigit()
                                Image(systemName: "chevron.right").font(.caption)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Händler anlernen")
            .toolbar { Button("Fertig") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                if count > 0 {
                    Button("\(count) Umsätze bestätigen") { confirming = true }
                        .buttonStyle(.borderedProminent).padding()
                        .frame(maxWidth: .infinity).background(.bar)
                }
            }
            .confirmationDialog(
                "Vorschläge für \(count) Umsätze übernehmen?", isPresented: $confirming,
                titleVisibility: .visible
            ) {
                Button("Bestätigen") { apply(queue.batch(selected)) }
            } message: {
                Text("Gilt auch für künftige Treffer. Händler- und Branchenregeln werden neu ausgewertet.")
            }
            .sheet(item: $editing) { group in
                MerchantGroupEditor(group: group) { edits in
                    editing = nil
                    apply(edits)
                }
            }
            .alert("Korrekturen konnten nicht gespeichert werden", isPresented: $failed) { Button("OK") {} }
        }
    }

    private func apply(_ edits: [String: MerchantCorrection]) {
        guard !edits.isEmpty else { return }
        if save(edits) { selected.removeAll() } else { failed = true }
    }
}

private struct MerchantGroupEditor: View {
    @Environment(\.dismiss) private var dismiss
    let group: MerchantReviewQueue.Group
    let save: ([String: MerchantCorrection]) -> Void
    @State private var name = ""
    @State private var type = ""
    @State private var excluded = Set<String>()

    init(group: MerchantReviewQueue.Group, save: @escaping ([String: MerchantCorrection]) -> Void) {
        self.group = group
        self.save = save
        _name = State(initialValue: group.prefilledName)
        _type = State(initialValue: group.type ?? "")
    }

    var body: some View {
        let keys = group.keys.subtracting(excluded)
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let industry = type.trimmingCharacters(in: .whitespacesAndNewlines)
        NavigationStack {
            Form {
                Section {
                    TextField("Händler", text: $name)
                    TextField("Branche", text: $type)
                    Menu("Branche auswählen") {
                        ForEach(Set(GermanMerchants.knownTypes.values).sorted(), id: \.self) { value in
                            Button(value) { type = value }
                        }
                    }
                } footer: {
                    Text("Gilt auch für künftige Treffer mit gleicher Kennung. Budgetregeln werden neu ausgewertet.")
                }
                Section("Umsätze (\(group.rows.count))") {
                    ForEach(group.rows) { item in
                        let key = TransactionCategorizer.correctionKey(item.booking)
                        Button {
                            if !excluded.insert(key).inserted { excluded.remove(key) }
                        } label: {
                            HStack {
                                Image(systemName: excluded.contains(key) ? "circle" : "checkmark.circle.fill")
                                VStack(alignment: .leading) {
                                    Text(item.booking.date + " · " + TransactionRowFormatting.formattedAmount(cents: item.booking.cents))
                                        .bold()
                                    Text(item.booking.details).font(.caption)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }
                Text("Umsätze mit derselben Händlerkennung werden gemeinsam ausgewählt.").font(.footnote)
            }
            .navigationTitle("Vorschlag prüfen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bestätigen") {
                        let edit = MerchantCorrection(name: cleaned, type: industry)
                        save(Dictionary(uniqueKeysWithValues: keys.map { ($0, edit) }))
                    }.disabled(keys.isEmpty || cleaned.isEmpty || industry.isEmpty)
                }
            }
        }
    }
}
#endif

#if DEBUG
import UniformTypeIdentifiers

private struct TrainingDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(_ examples: [MerchantExample]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        data = try encoder.encode(examples)
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct MerchantExportView: View {
    let examples: [MerchantExample]
    @State private var selected = Set<MerchantExample>()
    @State private var document: TrainingDocument?
    @State private var exporting = false
    @State private var failed = false

    var body: some View {
        List {
            Section {
                Text(
                    "Prüfe jeden Eintrag. Namen und Orte können enthalten sein. Wähle nur öffentliche Händler ohne persönliche Angaben. Speichere die Datei außerhalb des Projekts."
                )
                Text("Ähnlichkeit ist keine Trefferwahrscheinlichkeit. Regeln haben keinen Messwert.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(examples, id: \.self) { example in
                Toggle(
                    isOn: Binding(
                        get: { selected.contains(example) },
                        set: { enabled in
                            if enabled { selected.insert(example) } else { selected.remove(example) }
                        })
                ) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(example.descriptor).bold()
                        Text("Vorschlag: " + (example.predictedMerchant ?? "–") + " · " + (example.predictedType ?? "–"))
                        Text("Bestätigt: " + example.merchant + " · " + (example.businessType ?? "–"))
                        Text(example.modelVersion).font(.caption)
                        if let score = example.merchantSimilarity {
                            Text("Ähnlichkeit: " + score.formatted(.percent)).font(.caption)
                        }
                    }.font(.subheadline)
                }
            }
        }
        .navigationTitle("Export prüfen")
        .safeAreaInset(edge: .bottom) {
            Button("Als JSON sichern (\(selected.count))") {
                do {
                    document = try TrainingDocument(examples.filter { selected.contains($0) })
                    exporting = true
                } catch { failed = true }
            }.disabled(selected.isEmpty).buttonStyle(.borderedProminent).padding().background(.bar)
        }
        .fileExporter(
            isPresented: $exporting, document: document, contentType: .json,
            defaultFilename: "fairshare-merchant-training"
        ) { result in
            if case .failure = result { failed = true }
            document = nil
        }
        .alert("Export fehlgeschlagen", isPresented: $failed) { Button("OK") {} }
    }
}
#endif
