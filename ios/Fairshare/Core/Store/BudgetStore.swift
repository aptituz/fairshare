// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Observation

@MainActor
@Observable
final class BudgetStore {
    private static let selectedMonthStorageKey = "fairshare.selectedMonth"

    private let api: FairshareAPIProviding
    private let userDefaults: UserDefaults
    private let onUnauthorized: @MainActor () async -> Void

    private(set) var selectedMonth: YearMonth
    private(set) var summary: MonthlySummaryResponse?
    private(set) var categories: [CategoryResponse] = []
    private(set) var persons: [PersonResponse] = []
    private(set) var savingsAccounts: [SavingsAccountResponse] = []
    private(set) var budgetItems: [BudgetItemResponse] = []
    private(set) var isLoading = false
    private(set) var isSaving = false
    private(set) var errorMessage: String?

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
            async let fetchedAccounts = api.fetchSavingsAccounts()
            async let fetchedItems = api.fetchBudgetItems(type: nil, month: targetMonth)

            let (summaryResp, categoriesResp, personsResp, accountsResp, itemsResp) = try await (
                fetchedSummary,
                fetchedCategories,
                fetchedPersons,
                fetchedAccounts,
                fetchedItems
            )
            guard selectedMonth == targetMonth else { return }
            summary = summaryResp
            categories = categoriesResp
            persons = personsResp
            savingsAccounts = accountsResp
            budgetItems = itemsResp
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

    func selectMonth(_ month: YearMonth) async {
        guard month != selectedMonth else { return }
        selectedMonth = month
        userDefaults.set(month.apiString, forKey: Self.selectedMonthStorageKey)
        await loadAll()
    }

    func shiftMonth(by delta: Int) async {
        await selectMonth(selectedMonth.adding(months: delta))
    }

    func selectYear(_ year: Int) async {
        await selectMonth(YearMonth(year: year, month: selectedMonth.month))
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

    func savingsAccountName(for accountId: Int64) -> String {
        savingsAccounts.first(where: { $0.id == accountId })?.name ?? "Unbekannt"
    }

    func reset() {
        summary = nil
        categories = []
        persons = []
        savingsAccounts = []
        budgetItems = []
        errorMessage = nil
        isLoading = false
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

    func fetchWealthSummary(year: Int) async throws -> [SavingsAccountBalanceSummaryResponse] {
        try await performRequest { try await api.fetchWealthSummary(year: year) }
    }

    func fetchWealthBalances(year: Int) async throws -> [SavingsAccountBalanceMonthResponse] {
        try await performRequest { try await api.fetchWealthBalances(year: year) }
    }

    func createSavingsAccountBalance(
        accountId: Int64,
        date: String,
        amount: Decimal
    ) async throws {
        try await performMutation {
            _ = try await api.createSavingsAccountBalance(
                accountId: accountId,
                request: CreateSavingsAccountBalanceRequest(balanceDate: date, balanceAmount: amount)
            )
        }
    }

    func createSavingsAccountBalancesBulk(
        date: String,
        entries: [SavingsAccountBalanceInput]
    ) async throws {
        try await performMutation {
            _ = try await api.createSavingsAccountBalancesBulk(
                CreateSavingsAccountBalancesRequest(balanceDate: date, balances: entries)
            )
        }
    }

    func deleteSavingsAccountBalance(id: Int64) async throws {
        try await performMutation {
            try await api.deleteSavingsAccountBalance(id: id)
        }
    }

    // MARK: - Budget Items CRUD & Lifecycle

    func createBudgetItem(_ request: CreateBudgetItemRequest) async throws {
        try await performMutationAndRefresh {
            _ = try await api.createBudgetItem(request)
        }
    }

    func updateBudgetItem(id: Int64, _ request: UpdateBudgetItemRequest) async throws {
        try await performMutationAndRefresh {
            _ = try await api.updateBudgetItem(id: id, request)
        }
    }

    func deleteBudgetItem(id: Int64) async throws {
        try await performMutationAndRefresh {
            try await api.deleteBudgetItem(id: id)
        }
    }

    func changeBudgetItemValue(
        id: Int64,
        amount: Decimal,
        startMonth: YearMonth,
        endMonth: YearMonth?
    ) async throws {
        try await performMutationAndRefresh {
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
        try await performMutationAndRefresh {
            _ = try await api.overrideBudgetItemMonth(
                id: id,
                BudgetItemOverrideRequest(month: month.apiString, amount: amount)
            )
        }
    }

    func suspendBudgetItem(id: Int64, startMonth: YearMonth, endMonth: YearMonth?) async throws {
        try await performMutationAndRefresh {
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
        try await performMutationAndRefresh {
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
        try await performMutationAndRefresh {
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
        try await performMutationAndRefresh {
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
        await loadAll()
        return created
    }

    func updateCategory(id: Int64, name: String) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try await performMutationAndRefresh {
            _ = try await api.updateCategory(id: id, UpdateCategoryRequest(name: trimmed))
        }
    }

    func deleteCategory(id: Int64) async throws {
        try await performMutationAndRefresh {
            try await api.deleteCategory(id: id)
        }
    }

    // MARK: - Persons CRUD

    func createPerson(name: String) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try await performMutationAndRefresh {
            _ = try await api.createPerson(CreatePersonRequest(name: trimmed))
        }
    }

    func updatePerson(id: Int64, name: String, username: String) async throws {
        try await performMutationAndRefresh {
            _ = try await api.updatePerson(
                id: id,
                UpdatePersonRequest(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    username: username.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            )
        }
    }

    func setPersonPassword(id: Int64, newPassword: String) async throws {
        try await performMutationAndRefresh {
            try await api.setPersonPassword(id: id, newPassword: newPassword)
        }
    }

    // MARK: - Savings Accounts CRUD

    func createSavingsAccount(
        name: String,
        ownerId: Int64?,
        startDate: String,
        endDate: String?
    ) async throws {
        try await performMutationAndRefresh {
            _ = try await api.createSavingsAccount(
                CreateSavingsAccountRequest(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    ownerId: ownerId,
                    startDate: startDate,
                    endDate: endDate
                )
            )
        }
    }

    func updateSavingsAccount(
        id: Int64,
        name: String,
        ownerId: Int64?,
        startDate: String,
        endDate: String?
    ) async throws {
        try await performMutationAndRefresh {
            _ = try await api.updateSavingsAccount(
                id: id,
                UpdateSavingsAccountRequest(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    ownerId: ownerId,
                    startDate: startDate,
                    endDate: endDate
                )
            )
        }
    }

    func deleteSavingsAccount(id: Int64) async throws {
        try await performMutationAndRefresh {
            try await api.deleteSavingsAccount(id: id)
        }
    }

    // MARK: - Data Transfer

    func exportData() async throws -> Data {
        try await performRequest { try await api.exportData() }
    }

    func importData(_ payloadData: Data) async throws {
        try await performMutationAndRefresh {
            try await api.importData(payloadData)
        }
    }

    // MARK: - Helpers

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

    private func performMutationAndRefresh(_ operation: () async throws -> Void) async throws {
        try await performMutation(operation)
        await loadAll()
    }
}
