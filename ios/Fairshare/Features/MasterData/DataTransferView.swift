// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI
import UniformTypeIdentifiers

enum ImportPayloadValidator {
    static let maxFileSizeBytes = 20 * 1024 * 1024

    enum ValidationError: LocalizedError, Equatable {
        case fileTooLarge(maxMegabytes: Int)
        case invalidJSON

        var errorDescription: String? {
            switch self {
            case let .fileTooLarge(maxMegabytes):
                return "Die ausgewählte Datei ist zu groß (maximal \(maxMegabytes) MB)."
            case .invalidJSON:
                return "Die ausgewählte Datei enthält kein gültiges JSON."
            }
        }
    }

    static func loadAndValidate(from url: URL, maxBytes: Int = maxFileSizeBytes) throws -> Data {
        let maxMegabytes = max(1, maxBytes / (1024 * 1024))
        if let resourceValues = try? url.resourceValues(forKeys: [.fileSizeKey]),
            let fileSize = resourceValues.fileSize,
            fileSize > maxBytes
        {
            throw ValidationError.fileTooLarge(maxMegabytes: maxMegabytes)
        }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        return try validate(data: data, maxBytes: maxBytes)
    }

    static func validate(data: Data, maxBytes: Int = maxFileSizeBytes) throws -> Data {
        let maxMegabytes = max(1, maxBytes / (1024 * 1024))
        guard data.count <= maxBytes else {
            throw ValidationError.fileTooLarge(maxMegabytes: maxMegabytes)
        }
        guard (try? JSONSerialization.jsonObject(with: data)) != nil else {
            throw ValidationError.invalidJSON
        }
        return data
    }
}

struct JSONExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct DataTransferView: View {
    let auth: AuthStore
    @Bindable var store: BudgetStore

    @State private var isExporting = false
    @State private var exportDocument: JSONExportDocument?
    @State private var isExporterPresented = false
    @State private var isImportSheetPresented = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    private var defaultExportFilename: String {
        let dateTag = ISODateHelper.isoString(from: Date())
        return "fairshare-export-\(dateTag).json"
    }

    var body: some View {
        Form {
            Section("Kontoauszüge") {
                NavigationLink("Umsätze") { DKBImportView(auth: auth, store: store) }
            }
            Section {
                Button {
                    Task { await prepareExport() }
                } label: {
                    HStack {
                        Label("Daten exportieren", systemImage: "square.and.arrow.up")
                        Spacer()
                        if isExporting {
                            ProgressView()
                        }
                    }
                }
                .disabled(isExporting)
            } header: {
                Text("Export")
            } footer: {
                Text("Sichere den kompletten Datenbestand als JSON-Datei.")
            }

            Section {
                Button(role: .destructive) {
                    isImportSheetPresented = true
                } label: {
                    Label("Daten importieren", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("Import")
            } footer: {
                Text("Achtung: Der Import überschreibt den aktuellen Datenbestand vollständig.")
            }

            if let statusMessage {
                Section {
                    Label(statusMessage, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Import / Export")
        .fileExporter(
            isPresented: $isExporterPresented,
            document: exportDocument,
            contentType: .json,
            defaultFilename: defaultExportFilename
        ) { result in
            switch result {
            case .success:
                statusMessage = "Export erfolgreich gespeichert."
                errorMessage = nil
            case let .failure(error):
                errorMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $isImportSheetPresented) {
            ImportDataSheet(store: store) {
                statusMessage = "Import erfolgreich abgeschlossen."
                errorMessage = nil
            }
        }
    }

    private func prepareExport() async {
        isExporting = true
        errorMessage = nil
        statusMessage = nil
        defer { isExporting = false }

        do {
            let rawData = try await store.exportData()
            let formattedData: Data
            if let jsonObj = try? JSONSerialization.jsonObject(with: rawData),
                let pretty = try? JSONSerialization.data(withJSONObject: jsonObj, options: [.prettyPrinted, .sortedKeys])
            {
                formattedData = pretty
            } else {
                formattedData = rawData
            }
            exportDocument = JSONExportDocument(data: formattedData)
            isExporterPresented = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ImportDataSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let onImported: () -> Void

    @State private var isFilePickerPresented = false
    @State private var selectedFileName: String?
    @State private var selectedPayloadData: Data?
    @State private var confirmationText = ""
    @State private var isImporting = false
    @State private var errorMessage: String?

    private var canImport: Bool {
        selectedPayloadData != nil && confirmationText == "IMPORTIEREN" && !isImporting
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(
                        "Der Import überschreibt den aktuellen Datenbestand vollständig.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange)
                }

                Section("Exportdatei (JSON)") {
                    Button {
                        isFilePickerPresented = true
                    } label: {
                        LabeledContent("Datei") {
                            Text(selectedFileName ?? "Auswählen…")
                                .foregroundStyle(selectedFileName == nil ? Color.accentColor : Color.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                }

                Section {
                    TextField("IMPORTIEREN", text: $confirmationText)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                } header: {
                    Text("Bestätigung")
                } footer: {
                    Text("Gib zur Bestätigung \"IMPORTIEREN\" ein.")
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Daten importieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Importieren", role: .destructive) {
                        Task { await runImport() }
                    }
                    .disabled(!canImport)
                }
            }
            .fileImporter(
                isPresented: $isFilePickerPresented,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleFileSelection(result)
            }
        }
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        errorMessage = nil
        switch result {
        case let .success(urls):
            guard let url = urls.first else { return }
            let didStartAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didStartAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try ImportPayloadValidator.loadAndValidate(from: url)
                selectedPayloadData = data
                selectedFileName = url.lastPathComponent
            } catch let validationError as ImportPayloadValidator.ValidationError {
                errorMessage = validationError.localizedDescription
            } catch {
                errorMessage = "Ungültige JSON-Datei: \(error.localizedDescription)"
            }
        case let .failure(error):
            errorMessage = error.localizedDescription
        }
    }

    private func runImport() async {
        guard let payload = selectedPayloadData else { return }
        isImporting = true
        errorMessage = nil
        defer { isImporting = false }

        do {
            try await store.importData(payload)
            onImported()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
