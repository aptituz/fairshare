// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Observation

@MainActor
@Observable
final class BudgetStore {
    private static let selectedMonthStorageKey = "fairshare.selectedMonth"

    private struct ActiveBudgetItemFilter: Equatable {
        let type: BudgetItemType
        let personId: Int64?
        let shared: Bool
    }

    private let api: FairshareAPIProviding
    private let userDefaults: UserDefaults
    private let onUnauthorized: @MainActor () async -> Void

    private(set) var selectedMonth: YearMonth
    private(set) var summary: MonthlySummaryResponse?
    private(set) var costSplit: MonthlyCostSplitResponse?
    private(set) var categories: [CategoryResponse] = []
    private(set) var persons: [PersonResponse] = []
    private(set) var bankAccounts: [BankAccountResponse] = []
    private(set) var supportsBankAccounts = false
    private(set) var budgetItems: [BudgetItemResponse] = []
    private(set) var sharedBudgetItems: [BudgetItemResponse] = []
    private(set) var isLoading = false
    private(set) var isCostSplitLoading = false
    private(set) var isBudgetItemsLoading = false
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    private var referenceDataLoaded = false
    private var activeBudgetItemFilter: ActiveBudgetItemFilter?

    init(
        api: FairshareAPIProviding,
        userDefaults: UserDefaults = .standard,
        onUnauthorized: @escaping @MainActor () async -> Void = {}
    ) {
        self.api = api
        self.userDefaults = userDefaults
        self.onUnauthorized = onUnauthorized
        if let saved = userDefaults.string(forKey: Self.selectedMonthStorageKey),
            let parsed = YearMonth(apiString: saved)
        {
            self.selectedMonth = parsed
        } else {
            self.selectedMonth = YearMonth.current()
        }
    }

    var selectedYear: Int {
        selectedMonth.year
    }

    var incomeCategories: [CategoryResponse] {
        categories
            .filter { $0.type == .income }
            .sorted { ($0.rank, $0.name) < ($1.rank, $1.name) }
    }

    var expenseCategories: [CategoryResponse] {
        categories
            .filter { $0.type == .expense }
            .sorted { ($0.rank, $0.name) < ($1.rank, $1.name) }
    }

    var sortedPersons: [PersonResponse] {
        persons.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: - Core Loading

    func loadAll() async {
        let targetMonth = selectedMonth
        isLoading = true
        errorMessage = nil

        do {
            async let fetchedSummary = api.fetchMonthlySummary(month: targetMonth)
            async let fetchedCategories = api.fetchCategories()
            async let fetchedPersons = api.fetchPersons()
            async let fetchedAccounts = api.fetchBankAccounts()

            let (summaryResp, categoriesResp, personsResp, accountsResp) = try await (
                fetchedSummary,
                fetchedCategories,
                fetchedPersons,
                fetchedAccounts
            )
            guard selectedMonth == targetMonth else { return }
            summary = summaryResp
            costSplit = nil
            categories = categoriesResp
            persons = personsResp
            bankAccounts = accountsResp
            supportsBankAccounts = await api.supportsBankAccounts()
            referenceDataLoaded = true
            isLoading = false
        } catch let apiError as APIError where apiError.isUnauthorized {
            guard selectedMonth == targetMonth else { return }
            isLoading = false
            reset()
            await onUnauthorized()
        } catch {
            guard selectedMonth == targetMonth else { return }
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func loadReferenceData() async {
        errorMessage = nil
        do {
            async let fetchedCategories = api.fetchCategories()
            async let fetchedPersons = api.fetchPersons()
            async let fetchedAccounts = api.fetchBankAccounts()

            let (categoriesResp, personsResp, accountsResp) = try await (
                fetchedCategories,
                fetchedPersons,
                fetchedAccounts
            )
            categories = categoriesResp
            persons = personsResp
            bankAccounts = accountsResp
            supportsBankAccounts = await api.supportsBankAccounts()
            referenceDataLoaded = true
        } catch let apiError as APIError where apiError.isUnauthorized {
            reset()
            await onUnauthorized()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadSummary() async {
        let targetMonth = selectedMonth
        isLoading = true
        errorMessage = nil

        do {
            let summaryResp = try await api.fetchMonthlySummary(month: targetMonth)
            guard selectedMonth == targetMonth else { return }
            summary = summaryResp
            isLoading = false
        } catch let apiError as APIError where apiError.isUnauthorized {
            guard selectedMonth == targetMonth else { return }
            isLoading = false
            reset()
            await onUnauthorized()
        } catch {
            guard selectedMonth == targetMonth else { return }
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func loadCostSplit() async {
        let targetMonth = selectedMonth
        isCostSplitLoading = true
        errorMessage = nil

        do {
            let splitResp = try await api.fetchCostSplit(month: targetMonth)
            guard selectedMonth == targetMonth else { return }
            costSplit = splitResp
            isCostSplitLoading = false
        } catch let apiError as APIError where apiError.isUnauthorized {
            guard selectedMonth == targetMonth else { return }
            isCostSplitLoading = false
            reset()
            await onUnauthorized()
        } catch {
            guard selectedMonth == targetMonth else { return }
            isCostSplitLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func overviewBudgetItems(for month: YearMonth) async throws -> [BudgetItemResponse] {
        try await performRequest { try await api.fetchBudgetItems(type: nil, month: month, personId: nil, shared: nil) }
    }

    func statementBudgetItems(for owner: Int64) async throws -> [BudgetItemResponse] {
        try await performRequest { try await api.fetchBudgetItems(type: nil, month: nil, personId: owner, shared: nil) }
    }

    func loadSharedBudgetItems() async {
        do {
            let itemsResp = try await api.fetchBudgetItems(
                type: nil,
                month: nil,
                personId: nil,
                shared: true
            )
            sharedBudgetItems = itemsResp
        } catch let apiError as APIError where apiError.isUnauthorized {
            reset()
            await onUnauthorized()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadBudgetItems(type: BudgetItemType, personId: Int64?, shared: Bool) async {
        let targetMonth = selectedMonth
        let filter = ActiveBudgetItemFilter(type: type, personId: personId, shared: shared)
        activeBudgetItemFilter = filter
        isBudgetItemsLoading = true
        errorMessage = nil

        do {
            let itemsResp = try await api.fetchBudgetItems(
                type: type,
                month: targetMonth,
                personId: shared ? nil : personId,
                shared: shared ? true : nil
            )
            guard selectedMonth == targetMonth, activeBudgetItemFilter == filter else { return }
            budgetItems = itemsResp
            isBudgetItemsLoading = false
        } catch let apiError as APIError where apiError.isUnauthorized {
            guard selectedMonth == targetMonth else { return }
            isBudgetItemsLoading = false
            reset()
            await onUnauthorized()
        } catch {
            guard selectedMonth == targetMonth else { return }
            isBudgetItemsLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func selectMonth(_ month: YearMonth) async {
        guard month != selectedMonth else { return }
        let reloadSummary = summary != nil
        let reloadCostSplit = costSplit != nil
        selectedMonth = month
        userDefaults.set(month.apiString, forKey: Self.selectedMonthStorageKey)
        summary = nil
        costSplit = nil
        budgetItems = []

        if !referenceDataLoaded {
            await loadAll()
            return
        }

        if reloadSummary {
            await loadSummary()
        }
        if reloadCostSplit {
            await loadCostSplit()
        }
    }

    func shiftMonth(by delta: Int) async {
        await selectMonth(selectedMonth.adding(months: delta))
    }

    func selectYear(_ year: Int) async {
        let nextMonth = YearMonth(year: year, month: selectedMonth.month)
        guard nextMonth != selectedMonth else { return }
        selectedMonth = nextMonth
        userDefaults.set(nextMonth.apiString, forKey: Self.selectedMonthStorageKey)
        summary = nil
        costSplit = nil
        budgetItems = []
    }

    func shiftYear(by delta: Int) async {
        await selectYear(selectedMonth.year + delta)
    }

    func categoryRank(id categoryId: Int64?, fallbackName: String) -> Int {
        guard let categoryId else {
            return Int.max
        }
        if let match = categories.first(where: { $0.id == categoryId }) {
            return match.rank
        }
        if let fallbackMatch = categories.first(where: { $0.name == fallbackName }) {
            return fallbackMatch.rank
        }
        return Int.max
    }

    func categoryName(for categoryId: Int64?) -> String {
        guard let categoryId else { return "Keine Kategorie" }
        return categories.first(where: { $0.id == categoryId })?.name ?? "Keine Kategorie"
    }

    func personName(for personId: Int64?) -> String {
        guard let personId else { return "Gemeinsam" }
        return persons.first(where: { $0.id == personId })?.name ?? "Gemeinsam"
    }

    func bankAccountName(for accountId: Int64) -> String {
        bankAccounts.first(where: { $0.id == accountId })?.name ?? "Unbekannt"
    }

    func reset() {
        summary = nil
        costSplit = nil
        categories = []
        persons = []
        bankAccounts = []
        supportsBankAccounts = false
        budgetItems = []
        sharedBudgetItems = []
        referenceDataLoaded = false
        activeBudgetItemFilter = nil
        errorMessage = nil
        isLoading = false
        isCostSplitLoading = false
        isBudgetItemsLoading = false
        isSaving = false
    }

    // MARK: - Analytics & Wealth Fetches

    func fetchYearlySummary(year: Int) async throws -> YearlySummaryResponse {
        try await performRequest { try await api.fetchYearlySummary(year: year) }
    }

    func fetchMonthlySummary(month: YearMonth) async throws -> MonthlySummaryResponse {
        try await performRequest { try await api.fetchMonthlySummary(month: month) }
    }

    func fetchYearlyExpenses(year: Int, personId: Int64?) async throws -> YearlyExpenseSummaryResponse {
        try await performRequest { try await api.fetchYearlyExpenses(year: year, personId: personId) }
    }

    func fetchWealthBalances(year: Int) async throws -> [BankAccountBalanceMonthResponse] {
        try await performRequest { try await api.fetchWealthBalances(year: year) }
    }

    func createBankAccountBalance(
        accountId: Int64,
        date: String,
        amount: Decimal
    ) async throws {
        try await performMutation {
            _ = try await api.createBankAccountBalance(
                accountId: accountId,
                request: CreateBankAccountBalanceRequest(balanceDate: date, balanceAmount: amount)
            )
        }
    }

    func createBankAccountBalancesBulk(
        date: String,
        entries: [BankAccountBalanceInput]
    ) async throws {
        try await performMutation {
            _ = try await api.createBankAccountBalancesBulk(
                CreateBankAccountBalancesRequest(balanceDate: date, balances: entries)
            )
        }
    }

    func deleteBankAccountBalance(id: Int64) async throws {
        try await performMutation {
            try await api.deleteBankAccountBalance(id: id)
        }
    }

    // MARK: - Budget Items CRUD & Lifecycle

    @discardableResult
    func createBudgetItem(_ request: CreateBudgetItemRequest) async throws -> BudgetItemResponse {
        let created = try await performBudgetItemMutation {
            try await api.createBudgetItem(request)
        }
        if request.personId == nil || !sharedBudgetItems.isEmpty {
            await loadSharedBudgetItems()
        }
        return created
    }

    func updateBudgetItem(id: Int64, _ request: UpdateBudgetItemRequest) async throws {
        try await performBudgetItemMutation {
            _ = try await api.updateBudgetItem(id: id, request)
        }
    }

    func moveBudgetItem(id: Int64, personId: Int64?) async throws {
        try await performBudgetItemMutation {
            try await api.moveBudgetItem(id: id, personId: personId)
        }
    }

    var statementScope: String?
    enum DeletionConflict: Error { case assigned }

    func deleteBudgetItem(id: Int64, unassign: Bool = false) async throws {
        let library = statementScope.map {
            StatementLibrary(root: URL.applicationSupportDirectory.appending(path: "DKB"), scope: $0)
        }
        if !unassign, try library?.detachBudgetItem(id, commit: false) == true {
            throw DeletionConflict.assigned
        }
        try await performBudgetItemMutation {
            do {
                try await api.deleteBudgetItem(id: id, unassign: unassign)
            } catch APIError.budgetItemAssigned where !unassign {
                throw DeletionConflict.assigned
            }
        }
        if unassign { _ = try library?.detachBudgetItem(id, commit: true) }
    }

    func changeBudgetItemValue(
        id: Int64,
        amount: Decimal,
        startMonth: YearMonth,
        endMonth: YearMonth?
    ) async throws {
        try await performBudgetItemMutation {
            _ = try await api.changeBudgetItemValue(
                id: id,
                BudgetItemValueChangeRequest(
                    amount: amount,
                    startMonth: startMonth.apiString,
                    endMonth: endMonth?.apiString
                )
            )
        }
    }

    func overrideBudgetItemForMonth(id: Int64, month: YearMonth, amount: Decimal) async throws {
        try await performBudgetItemMutation {
            _ = try await api.overrideBudgetItemMonth(
                id: id,
                BudgetItemOverrideRequest(month: month.apiString, amount: amount)
            )
        }
    }

    func suspendBudgetItem(id: Int64, startMonth: YearMonth, endMonth: YearMonth?) async throws {
        try await performBudgetItemMutation {
            _ = try await api.suspendBudgetItem(
                id: id,
                SuspendBudgetItemRequest(
                    startMonth: startMonth.apiString,
                    endMonth: endMonth?.apiString
                )
            )
        }
    }

    func resumeBudgetItem(id: Int64, startMonth: YearMonth) async throws {
        try await performBudgetItemMutation {
            _ = try await api.resumeBudgetItem(
                id: id,
                ResumeBudgetItemRequest(startMonth: startMonth.apiString)
            )
        }
    }

    func fetchBudgetItemHistory(id: Int64) async throws -> [BudgetItemHistoryEntryResponse] {
        try await performRequest { try await api.fetchBudgetItemHistory(id: id) }
    }

    func deleteBudgetItemSuspension(id: Int64) async throws {
        try await performBudgetItemMutation {
            try await api.deleteBudgetItemSuspension(id: id)
        }
    }

    func fetchBudgetItemDueDates(id: Int64, year: Int) async throws -> BudgetItemDueDatesResponse {
        try await performRequest { try await api.fetchBudgetItemDueDates(id: id, year: year) }
    }

    func createCategoryCorrection(
        categoryId: Int64,
        month: YearMonth,
        actualAmount: Decimal,
        personId: Int64?
    ) async throws {
        try await performBudgetItemMutation {
            _ = try await api.createCategoryCorrection(
                CategoryCorrectionRequest(
                    categoryId: categoryId,
                    month: month.apiString,
                    actualAmount: actualAmount,
                    personId: personId
                )
            )
        }
    }

    // MARK: - Categories CRUD

    @discardableResult
    func createCategory(type: BudgetItemType, name: String) async throws -> CategoryResponse {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = try await performRequest {
            try await api.createCategory(CreateCategoryRequest(name: trimmed, type: type))
        }
        categories.append(created)
        invalidateMonthlyCaches()
        return created
    }

    func updateCategory(id: Int64, name: String) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try await performMutation {
            let updated = try await api.updateCategory(id: id, UpdateCategoryRequest(name: trimmed))
            if let index = categories.firstIndex(where: { $0.id == id }) {
                categories[index] = updated
            } else {
                categories.append(updated)
            }
            invalidateMonthlyCaches()
        }
    }

    func deleteCategory(id: Int64) async throws {
        try await performMutation {
            try await api.deleteCategory(id: id)
            categories.removeAll { $0.id == id }
            invalidateMonthlyCaches()
        }
    }

    // MARK: - Persons CRUD

    func createPerson(name: String) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try await performMutation {
            let created = try await api.createPerson(CreatePersonRequest(name: trimmed))
            persons.append(created)
            invalidateMonthlyCaches()
        }
    }

    func updatePerson(id: Int64, name: String, username: String) async throws {
        try await performMutation {
            let updated = try await api.updatePerson(
                id: id,
                UpdatePersonRequest(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    username: username.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            )
            if let index = persons.firstIndex(where: { $0.id == id }) {
                persons[index] = updated
            } else {
                persons.append(updated)
            }
            invalidateMonthlyCaches()
        }
    }

    func setPersonPassword(id: Int64, newPassword: String) async throws {
        try await performMutation {
            try await api.setPersonPassword(id: id, newPassword: newPassword)
            if let index = persons.firstIndex(where: { $0.id == id }) {
                let existing = persons[index]
                persons[index] = PersonResponse(
                    id: existing.id,
                    name: existing.name,
                    username: existing.username,
                    hasPassword: true
                )
            }
        }
    }

    // MARK: - Bank Accounts CRUD

    func createBankAccount(
        name: String,
        ownerId: Int64?,
        startDate: String,
        endDate: String?,
        iban: String? = nil
    ) async throws {
        try await performMutation {
            let trimmedIban = iban?.trimmingCharacters(in: .whitespacesAndNewlines)
            let created = try await api.createBankAccount(
                CreateBankAccountRequest(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    ownerId: ownerId,
                    startDate: startDate,
                    endDate: endDate,
                    iban: trimmedIban?.isEmpty == true ? nil : trimmedIban
                )
            )
            bankAccounts.append(created)
        }
    }

    func updateBankAccount(
        id: Int64,
        name: String,
        ownerId: Int64?,
        startDate: String,
        endDate: String?,
        iban: String? = nil
    ) async throws {
        try await performMutation {
            let trimmedIban = iban?.trimmingCharacters(in: .whitespacesAndNewlines)
            let updated = try await api.updateBankAccount(
                id: id,
                UpdateBankAccountRequest(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    ownerId: ownerId,
                    startDate: startDate,
                    endDate: endDate,
                    iban: trimmedIban?.isEmpty == true ? nil : trimmedIban
                )
            )
            if let index = bankAccounts.firstIndex(where: { $0.id == id }) {
                bankAccounts[index] = updated
            } else {
                bankAccounts.append(updated)
            }
        }
    }

    func deleteBankAccount(id: Int64) async throws {
        try await performMutation {
            try await api.deleteBankAccount(id: id)
            bankAccounts.removeAll { $0.id == id }
        }
    }

    func ensureBankAccount(
        iban: String,
        destination: StatementDestination,
        preferredName: String?,
        startDate: String
    ) async throws -> BankAccountResponse? {
        guard await api.supportsBankAccounts() else { return nil }
        let normalized = iban.filter { !$0.isWhitespace }.uppercased()
        guard !normalized.isEmpty else { return nil }

        if let existing = bankAccounts.first(where: { $0.normalizedIBAN == normalized }) {
            return existing
        }

        switch destination {
        case let .bankAccount(id):
            return try await attachIBAN(normalized, to: id, startDate: startDate)
        case .shared, .person:
            let ownerId: Int64?
            if case let .person(id) = destination {
                ownerId = id
            } else {
                ownerId = nil
            }
            let fallbackName = StatementDestination.defaultBankAccountName(
                iban: normalized,
                destination: destination,
                persons: persons
            )
            let trimmed = preferredName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let accountName = (trimmed?.isEmpty == false ? trimmed : nil) ?? fallbackName
            do {
                let created = try await performRequest {
                    try await api.createBankAccount(
                        CreateBankAccountRequest(
                            name: accountName,
                            ownerId: ownerId,
                            startDate: startDate,
                            endDate: nil,
                            iban: normalized
                        )
                    )
                }
                bankAccounts.append(created)
                return created
            } catch let apiError as APIError {
                if case let .httpError(statusCode, _, _, _, _) = apiError, statusCode == 409 {
                    let refreshed = try await performRequest { try await api.fetchBankAccounts() }
                    bankAccounts = refreshed
                    if let matched = refreshed.first(where: { $0.normalizedIBAN == normalized }) {
                        return matched
                    }
                }
                throw apiError
            }
        }
    }

    private func attachIBAN(_ normalized: String, to id: Int64, startDate: String) async throws -> BankAccountResponse? {
        guard let existing = bankAccounts.first(where: { $0.id == id }) else { return nil }
        guard existing.normalizedIBAN == nil else { throw DKBStatement.Failure.account }
        // Refresh before attaching so a cached empty IBAN cannot overwrite another device's link.
        let latest = try await performRequest { try await api.fetchBankAccounts() }
        bankAccounts = latest
        if let match = latest.first(where: { $0.normalizedIBAN == normalized }) { return match }
        guard let existing = latest.first(where: { $0.id == id }), existing.normalizedIBAN == nil else {
            throw DKBStatement.Failure.account
        }
        let updated = try await performRequest {
            try await api.updateBankAccount(
                id: id,
                UpdateBankAccountRequest(
                    name: existing.name,
                    ownerId: existing.ownerId,
                    startDate: existing.startDate ?? startDate,
                    endDate: existing.endDate,
                    iban: normalized
                )
            )
        }
        if let index = bankAccounts.firstIndex(where: { $0.id == id }) {
            bankAccounts[index] = updated
        } else {
            bankAccounts.append(updated)
        }
        return updated
    }

    // MARK: - Classification Rule Background Sync

    func syncClassificationRules(
        accountId: Int64,
        profile: CategorizationProfile,
        budgets: [BudgetItemResponse]
    ) async -> ClassificationRuleSync.Result {
        guard await api.supportsBankAccounts() else { return .init(profile: profile, failed: true) }
        return await ClassificationRuleSync.sync(
            accountId: accountId,
            profile: profile,
            api: api,
            categories: categories,
            budgets: budgets
        )
    }

    func deleteStatementRules(accountId: Int64) async throws {
        let rules = try await api.fetchClassificationRules(accountId: accountId)
        for rule in rules where rule.bankAccountId == accountId {
            if rule.matchType == .merchantAmount && rule.currency?.uppercased() != "EUR" { continue }
            try await api.deleteClassificationRule(accountId: accountId, id: rule.id)
        }
    }

    // MARK: - Data Transfer

    func exportData() async throws -> Data {
        try await performRequest { try await api.exportData() }
    }

    func importData(_ payloadData: Data) async throws {
        try await performMutation {
            try await api.importData(payloadData)
        }
        budgetItems = []
        await loadAll()
    }

    // MARK: - Helpers

    private func invalidateMonthlyCaches() {
        summary = nil
        costSplit = nil
    }

    private func performRequest<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch let apiError as APIError where apiError.isUnauthorized {
            reset()
            await onUnauthorized()
            throw apiError
        }
    }

    private func performMutation(_ operation: () async throws -> Void) async throws {
        isSaving = true
        defer { isSaving = false }
        try await performRequest(operation)
    }

    private func performBudgetItemMutation<T>(_ operation: () async throws -> T) async throws -> T {
        isSaving = true
        let result: T
        do {
            result = try await performRequest(operation)
        } catch {
            isSaving = false
            throw error
        }
        isSaving = false
        invalidateMonthlyCaches()
        if let filter = activeBudgetItemFilter {
            await loadBudgetItems(type: filter.type, personId: filter.personId, shared: filter.shared)
        }
        return result
    }
}
