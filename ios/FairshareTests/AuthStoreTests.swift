// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

actor StubFairshareAPI: FairshareAPIProviding {
    var currentURL = URL(string: "http://localhost:8080")!
    var tokenPresent = false
    var statusResult: Result<AuthStatusResponse, Error> = .success(AuthStatusResponse(ready: true))
    var loginResult: Result<AuthResponse, Error> = .success(AuthResponse(token: "jwt"))
    var setupResult: Result<AuthResponse, Error> = .success(AuthResponse(token: "setup-jwt"))
    var refreshResult = false
    var currentUserResult: Result<AuthUserResponse, Error> = .success(AuthUserResponse(username: "alex", name: "Alex"))
    var changePasswordResult: Result<AuthResponse, Error> = .success(AuthResponse(token: "new-jwt"))
    var categoriesResult: Result<[CategoryResponse], Error> = .success([])
    var personsResult: Result<[PersonResponse], Error> = .success([])
    var bankAccountsResult: Result<[BankAccountResponse], Error> = .success([])
    var budgetItemsResult: Result<[BudgetItemResponse], Error> = .success([])
    var monthlySummaryHandler: @Sendable (YearMonth) throws -> MonthlySummaryResponse = { _ in
        throw APIError.networkError("Not configured")
    }
    var costSplitHandler: @Sendable (YearMonth) throws -> MonthlyCostSplitResponse = { _ in
        MonthlyCostSplitResponse(
            totalHouseholdIncome: 0,
            totalHouseholdIncomeRecurring: 0,
            totalHouseholdExpenditure: 0,
            sharedHouseholdExpenditureTotal: 0,
            sharedHouseholdDueExpensesTotal: 0,
            personalHouseholdDueExpensesTotal: 0,
            sharedHouseholdReserveShare: 0,
            sharedHouseholdBudgetBalanceWithoutOneTimeIncome: 0,
            budgetPerPerson: 0,
            costSplit: []
        )
    }
    var yearlySummaryHandler: @Sendable (Int) throws -> YearlySummaryResponse = { year in
        YearlySummaryResponse(year: year, months: [])
    }
    var yearlyExpensesHandler: @Sendable (Int, Int64?) throws -> YearlyExpenseSummaryResponse = { year, _ in
        YearlyExpenseSummaryResponse(year: year, months: [])
    }
    var wealthBalancesResult: [BankAccountBalanceMonthResponse] = []
    var exportPayloadData = Data("{\"version\":1}".utf8)
    var importedPayloads: [Data] = []
    var logoutCount = 0
    var categoriesFetchCount = 0
    var personsFetchCount = 0
    var bankAccountsFetchCount = 0

    func setStatusResult(_ result: Result<AuthStatusResponse, Error>) { statusResult = result }
    func setTokenPresent(_ value: Bool) { tokenPresent = value }
    func setRefreshResult(_ value: Bool) { refreshResult = value }
    func setCategoriesResult(_ result: Result<[CategoryResponse], Error>) { categoriesResult = result }
    func setPersonsResult(_ result: Result<[PersonResponse], Error>) { personsResult = result }
    func setBankAccountsResult(_ result: Result<[BankAccountResponse], Error>) { bankAccountsResult = result }
    func setBudgetItemsResult(_ result: Result<[BudgetItemResponse], Error>) { budgetItemsResult = result }
    func setMonthlySummaryHandler(_ handler: @escaping @Sendable (YearMonth) throws -> MonthlySummaryResponse) {
        monthlySummaryHandler = handler
    }
    func setCostSplitHandler(_ handler: @escaping @Sendable (YearMonth) throws -> MonthlyCostSplitResponse) {
        costSplitHandler = handler
    }

    func baseURL() async -> URL { currentURL }
    func setBaseURL(_ url: URL) async { currentURL = url }
    func hasAccessToken() async -> Bool { tokenPresent }

    func fetchAuthStatus() async throws -> AuthStatusResponse { try statusResult.get() }

    func setup(username: String, password: String) async throws -> AuthResponse {
        let response = try setupResult.get()
        tokenPresent = true
        return response
    }

    func login(username: String, password: String) async throws -> AuthResponse {
        let response = try loginResult.get()
        tokenPresent = true
        return response
    }

    func refreshAccessToken() async -> Bool {
        if refreshResult { tokenPresent = true }
        return refreshResult
    }

    func logout() async {
        logoutCount += 1
        tokenPresent = false
    }

    func fetchCurrentUser() async throws -> AuthUserResponse { try currentUserResult.get() }

    func changePassword(currentPassword: String, newPassword: String) async throws -> AuthResponse {
        try changePasswordResult.get()
    }

    func fetchMonthlySummary(month: YearMonth) async throws -> MonthlySummaryResponse {
        try monthlySummaryHandler(month)
    }

    func fetchCostSplit(month: YearMonth) async throws -> MonthlyCostSplitResponse {
        try costSplitHandler(month)
    }

    func fetchYearlySummary(year: Int) async throws -> YearlySummaryResponse {
        try yearlySummaryHandler(year)
    }

    func fetchYearlyExpenses(year: Int, personId: Int64?) async throws -> YearlyExpenseSummaryResponse {
        try yearlyExpensesHandler(year, personId)
    }

    func fetchCategories() async throws -> [CategoryResponse] {
        categoriesFetchCount += 1
        return try categoriesResult.get()
    }

    func createCategory(_ request: CreateCategoryRequest) async throws -> CategoryResponse {
        CategoryResponse(id: 99, name: request.name, type: request.type, rank: 99)
    }

    func updateCategory(id: Int64, _ request: UpdateCategoryRequest) async throws -> CategoryResponse {
        CategoryResponse(id: id, name: request.name, type: .expense, rank: 1)
    }

    func deleteCategory(id: Int64) async throws {}

    func fetchPersons() async throws -> [PersonResponse] {
        personsFetchCount += 1
        return try personsResult.get()
    }

    func createPerson(_ request: CreatePersonRequest) async throws -> PersonResponse {
        PersonResponse(id: 99, name: request.name, username: request.name.lowercased(), hasPassword: false)
    }

    func updatePerson(id: Int64, _ request: UpdatePersonRequest) async throws -> PersonResponse {
        PersonResponse(id: id, name: request.name, username: request.username, hasPassword: true)
    }

    func setPersonPassword(id: Int64, newPassword: String) async throws {}

    func fetchBankAccounts() async throws -> [BankAccountResponse] {
        bankAccountsFetchCount += 1
        return try bankAccountsResult.get()
    }

    func createBankAccount(_ request: CreateBankAccountRequest) async throws -> BankAccountResponse {
        BankAccountResponse(id: 99, name: request.name, ownerId: request.ownerId, startDate: request.startDate, endDate: request.endDate)
    }

    func updateBankAccount(id: Int64, _ request: UpdateBankAccountRequest) async throws -> BankAccountResponse {
        BankAccountResponse(id: id, name: request.name, ownerId: request.ownerId, startDate: request.startDate, endDate: request.endDate)
    }

    func deleteBankAccount(id: Int64) async throws {}

    func fetchWealthBalances(year: Int) async throws -> [BankAccountBalanceMonthResponse] { wealthBalancesResult }

    func createBankAccountBalance(
        accountId: Int64,
        request: CreateBankAccountBalanceRequest
    ) async throws -> BankAccountBalanceResponse {
        BankAccountBalanceResponse(
            id: 1,
            bankAccountId: accountId,
            balanceDate: request.balanceDate,
            balanceAmount: request.balanceAmount
        )
    }

    func createBankAccountBalancesBulk(
        _ request: CreateBankAccountBalancesRequest
    ) async throws -> [BankAccountBalanceResponse] {
        request.balances.enumerated().map { idx, entry in
            BankAccountBalanceResponse(
                id: Int64(idx + 1),
                bankAccountId: entry.bankAccountId,
                balanceDate: request.balanceDate,
                balanceAmount: entry.balanceAmount
            )
        }
    }

    func deleteBankAccountBalance(id: Int64) async throws {}

    func fetchBudgetItems(
        type: BudgetItemType?,
        month: YearMonth?,
        personId: Int64?,
        shared: Bool?
    ) async throws -> [BudgetItemResponse] {
        try budgetItemsResult.get()
    }

    func createBudgetItem(_ request: CreateBudgetItemRequest) async throws -> BudgetItemResponse {
        BudgetItemResponse(
            id: 99,
            name: request.name,
            amount: request.amount,
            type: request.type,
            frequency: request.frequency ?? .monthly,
            monthlyAmount: request.amount,
            planned: request.planned ?? true,
            startDate: request.startDate ?? "2026-01-01"
        )
    }

    func updateBudgetItem(id: Int64, _ request: UpdateBudgetItemRequest) async throws -> BudgetItemResponse {
        BudgetItemResponse(
            id: id,
            name: request.name,
            amount: request.amount,
            type: .expense,
            frequency: request.frequency ?? .monthly,
            monthlyAmount: request.amount,
            planned: request.planned ?? true,
            startDate: request.startDate ?? "2026-01-01"
        )
    }

    func moveBudgetItem(id: Int64, personId: Int64?) async throws { fatalError("Unexpected move") }
    func deleteBudgetItem(id: Int64, unassign: Bool) async throws {}

    func overrideBudgetItemMonth(id: Int64, _ request: BudgetItemOverrideRequest) async throws -> BudgetItemResponse {
        BudgetItemResponse(
            id: id,
            name: "Override",
            amount: request.amount,
            type: .expense,
            frequency: .monthly,
            monthlyAmount: request.amount,
            planned: true,
            startDate: "\(request.month)-01"
        )
    }

    func changeBudgetItemValue(id: Int64, _ request: BudgetItemValueChangeRequest) async throws -> BudgetItemResponse {
        BudgetItemResponse(
            id: id,
            name: "Changed",
            amount: request.amount,
            type: .expense,
            frequency: .monthly,
            monthlyAmount: request.amount,
            planned: true,
            startDate: "\(request.startMonth)-01"
        )
    }

    func suspendBudgetItem(id: Int64, _ request: SuspendBudgetItemRequest) async throws -> BudgetItemResponse {
        BudgetItemResponse(
            id: id,
            name: "Suspended",
            amount: 0,
            type: .expense,
            frequency: .monthly,
            monthlyAmount: 0,
            planned: true,
            suspendedForMonth: true,
            startDate: "\(request.startMonth)-01"
        )
    }

    func resumeBudgetItem(id: Int64, _ request: ResumeBudgetItemRequest) async throws -> BudgetItemResponse {
        BudgetItemResponse(
            id: id,
            name: "Resumed",
            amount: 100,
            type: .expense,
            frequency: .monthly,
            monthlyAmount: 100,
            planned: true,
            suspendedForMonth: false,
            startDate: "\(request.startMonth)-01"
        )
    }

    func fetchBudgetItemHistory(id: Int64) async throws -> [BudgetItemHistoryEntryResponse] { [] }
    func deleteBudgetItemSuspension(id: Int64) async throws {}

    func fetchBudgetItemDueDates(id: Int64, year: Int) async throws -> BudgetItemDueDatesResponse {
        BudgetItemDueDatesResponse(
            budgetItemId: id,
            dueDates: ["\(year)-01"]
        )
    }

    func createCategoryCorrection(_ request: CategoryCorrectionRequest) async throws -> BudgetItemResponse? { nil }
    func exportData() async throws -> Data { exportPayloadData }
    func importData(_ payloadData: Data) async throws { importedPayloads.append(payloadData) }
}

@MainActor
final class AuthStoreTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suiteName = "com.fairshare.tests.authstore.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        addTeardownBlock {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        return defaults
    }

    func testBootstrapDetectsSetupRequiredWhenNotReady() async {
        let defaults = makeDefaults()
        let api = StubFairshareAPI()
        await api.setStatusResult(.success(AuthStatusResponse(ready: false)))
        let serverConfig = ServerConfigurationStore(userDefaults: defaults)
        let store = AuthStore(api: api, serverConfig: serverConfig)

        await store.bootstrap()

        XCTAssertEqual(store.phase, .unauthenticated)
        XCTAssertTrue(store.setupRequired)
        XCTAssertTrue(store.statusLoaded)
    }

    func testBootstrapRestoresSessionViaRefreshToken() async {
        let defaults = makeDefaults()
        let api = StubFairshareAPI()
        await api.setRefreshResult(true)
        let serverConfig = ServerConfigurationStore(userDefaults: defaults)
        let store = AuthStore(api: api, serverConfig: serverConfig)

        await store.bootstrap()

        XCTAssertEqual(store.phase, .authenticated(AuthUserResponse(username: "alex", name: "Alex")))
        XCTAssertTrue(store.isAuthenticated)
    }

    func testLoginAndLogoutLifecycle() async {
        let defaults = makeDefaults()
        let api = StubFairshareAPI()
        let serverConfig = ServerConfigurationStore(userDefaults: defaults)
        let store = AuthStore(api: api, serverConfig: serverConfig)

        await store.bootstrap()
        XCTAssertEqual(store.phase, .unauthenticated)

        let success = await store.submitCredentials(username: "alex", password: "secret")
        XCTAssertTrue(success)
        XCTAssertEqual(store.currentUser?.username, "alex")

        await store.logout()
        XCTAssertEqual(store.phase, .unauthenticated)
        let logouts = await api.logoutCount
        XCTAssertEqual(logouts, 1)
    }
}
