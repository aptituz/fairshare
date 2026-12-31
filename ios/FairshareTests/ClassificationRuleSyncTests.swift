// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

private actor MockClassificationSyncAPI: FairshareAPIProviding {
    var supported = true
    var failFetches = false
    var failCreates = false
    func setFailCreates(_ value: Bool) { failCreates = value }
    var remoteRules: [ClassificationRuleResponseDTO] = []
    var createdRequests: [ClassificationRuleRequestDTO] = []
    var replacedRequests: [(Int64, ClassificationRuleRequestDTO)] = []
    var deletedIDs: [Int64] = []
    var accounts: [BankAccountResponse] = []
    var persons: [PersonResponse] = []
    var createdAccounts: [CreateBankAccountRequest] = []
    var updatedAccounts: [(Int64, UpdateBankAccountRequest)] = []
    var conflictNextAccountCreate = false
    private var nextID: Int64 = 100
    private var nextAccountID: Int64 = 200

    func setRemoteRules(_ rules: [ClassificationRuleResponseDTO]) { remoteRules = rules }
    func setFailFetches(_ fail: Bool) { failFetches = fail }
    func setAccounts(_ values: [BankAccountResponse]) { accounts = values }
    func setPersons(_ values: [PersonResponse]) { persons = values }
    func setConflictNextAccountCreate(_ conflict: Bool) { conflictNextAccountCreate = conflict }

    func baseURL() async -> URL { URL(string: "https://example.com")! }
    func setBaseURL(_ url: URL) async {}
    func hasAccessToken() async -> Bool { true }
    func supportsBankAccounts() async -> Bool { supported }

    func fetchClassificationRules(accountId: Int64) async throws -> [ClassificationRuleResponseDTO] {
        if failFetches { throw APIError.networkError("offline") }
        return remoteRules.filter { $0.bankAccountId == accountId }
    }

    func createClassificationRule(
        accountId: Int64,
        _ request: ClassificationRuleRequestDTO
    ) async throws -> ClassificationRuleResponseDTO {
        if failCreates { throw APIError.networkError("offline") }
        createdRequests.append(request)
        let id = nextID
        nextID += 1
        let response = ClassificationRuleResponseDTO(
            id: id,
            bankAccountId: accountId,
            matchType: request.matchType,
            matchValue: request.matchValue,
            amount: request.amount,
            currency: request.currency,
            categoryId: request.categoryId,
            budgetItemId: request.budgetItemId,
            ignored: request.ignored
        )
        remoteRules.append(response)
        return response
    }

    func replaceClassificationRule(
        accountId: Int64,
        id: Int64,
        _ request: ClassificationRuleRequestDTO
    ) async throws -> ClassificationRuleResponseDTO {
        replacedRequests.append((id, request))
        let response = ClassificationRuleResponseDTO(
            id: id,
            bankAccountId: accountId,
            matchType: request.matchType,
            matchValue: request.matchValue,
            amount: request.amount,
            currency: request.currency,
            categoryId: request.categoryId,
            budgetItemId: request.budgetItemId,
            ignored: request.ignored
        )
        remoteRules.removeAll { $0.id == id }
        remoteRules.append(response)
        return response
    }

    func deleteClassificationRule(accountId: Int64, id: Int64) async throws {
        deletedIDs.append(id)
        remoteRules.removeAll { $0.id == id && $0.bankAccountId == accountId }
    }

    // Unused protocol stubs
    func fetchAuthStatus() async throws -> AuthStatusResponse { fatalError("Unexpected API call: \(#function)") }
    func setup(username: String, password: String) async throws -> AuthResponse { fatalError("Unexpected API call: \(#function)") }
    func login(username: String, password: String) async throws -> AuthResponse { fatalError("Unexpected API call: \(#function)") }
    func refreshAccessToken() async -> Bool { false }
    func logout() async {}
    func fetchCurrentUser() async throws -> AuthUserResponse { fatalError("Unexpected API call: \(#function)") }
    func changePassword(currentPassword: String, newPassword: String) async throws -> AuthResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func fetchMonthlySummary(month: YearMonth) async throws -> MonthlySummaryResponse { fatalError("Unexpected API call: \(#function)") }
    func fetchCostSplit(month: YearMonth) async throws -> MonthlyCostSplitResponse { fatalError("Unexpected API call: \(#function)") }
    func fetchYearlySummary(year: Int) async throws -> YearlySummaryResponse { fatalError("Unexpected API call: \(#function)") }
    func fetchYearlyExpenses(year: Int, personId: Int64?) async throws -> YearlyExpenseSummaryResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func fetchCategories() async throws -> [CategoryResponse] { [] }
    func createCategory(_ request: CreateCategoryRequest) async throws -> CategoryResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func updateCategory(id: Int64, _ request: UpdateCategoryRequest) async throws -> CategoryResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func deleteCategory(id: Int64) async throws {}
    func fetchPersons() async throws -> [PersonResponse] { persons }
    func createPerson(_ request: CreatePersonRequest) async throws -> PersonResponse { fatalError("Unexpected API call: \(#function)") }
    func updatePerson(id: Int64, _ request: UpdatePersonRequest) async throws -> PersonResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func setPersonPassword(id: Int64, newPassword: String) async throws {}
    func fetchBankAccounts() async throws -> [BankAccountResponse] { accounts }

    func createBankAccount(_ request: CreateBankAccountRequest) async throws -> BankAccountResponse {
        createdAccounts.append(request)
        if conflictNextAccountCreate {
            conflictNextAccountCreate = false
            throw APIError.httpError(
                statusCode: 409,
                message: "IBAN already exists",
                method: "POST",
                path: "/api/bank-accounts",
                requestId: nil
            )
        }
        let created = BankAccountResponse(
            id: nextAccountID,
            name: request.name,
            ownerId: request.ownerId,
            startDate: request.startDate,
            endDate: request.endDate,
            iban: request.iban
        )
        nextAccountID += 1
        accounts.append(created)
        return created
    }

    func updateBankAccount(
        id: Int64,
        _ request: UpdateBankAccountRequest
    ) async throws -> BankAccountResponse {
        updatedAccounts.append((id, request))
        let updated = BankAccountResponse(
            id: id,
            name: request.name,
            ownerId: request.ownerId,
            startDate: request.startDate,
            endDate: request.endDate,
            iban: request.iban
        )
        accounts.removeAll { $0.id == id }
        accounts.append(updated)
        return updated
    }
    func deleteBankAccount(id: Int64) async throws {}
    func fetchWealthBalances(year: Int) async throws -> [BankAccountBalanceMonthResponse] { [] }
    func createBankAccountBalance(accountId: Int64, request: CreateBankAccountBalanceRequest) async throws -> BankAccountBalanceResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func createBankAccountBalancesBulk(_ request: CreateBankAccountBalancesRequest) async throws -> [BankAccountBalanceResponse] { [] }
    func deleteBankAccountBalance(id: Int64) async throws {}
    func fetchBudgetItems(type: BudgetItemType?, month: YearMonth?, personId: Int64?, shared: Bool?) async throws -> [BudgetItemResponse] {
        []
    }
    func createBudgetItem(_ request: CreateBudgetItemRequest) async throws -> BudgetItemResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func updateBudgetItem(id: Int64, _ request: UpdateBudgetItemRequest) async throws -> BudgetItemResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func moveBudgetItem(id: Int64, personId: Int64?) async throws { fatalError("Unexpected move") }
    func deleteBudgetItem(id: Int64, unassign: Bool) async throws {}
    func overrideBudgetItemMonth(id: Int64, _ request: BudgetItemOverrideRequest) async throws -> BudgetItemResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func changeBudgetItemValue(id: Int64, _ request: BudgetItemValueChangeRequest) async throws -> BudgetItemResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func suspendBudgetItem(id: Int64, _ request: SuspendBudgetItemRequest) async throws -> BudgetItemResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func resumeBudgetItem(id: Int64, _ request: ResumeBudgetItemRequest) async throws -> BudgetItemResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func fetchBudgetItemHistory(id: Int64) async throws -> [BudgetItemHistoryEntryResponse] { [] }
    func deleteBudgetItemSuspension(id: Int64) async throws {}
    func fetchBudgetItemDueDates(id: Int64, year: Int) async throws -> BudgetItemDueDatesResponse {
        fatalError("Unexpected API call: \(#function)")
    }
    func createCategoryCorrection(_ request: CategoryCorrectionRequest) async throws -> BudgetItemResponse? { nil }
    func exportData() async throws -> Data { Data() }
    func importData(_ payloadData: Data) async throws {}
}

final class ClassificationRuleSyncTests: XCTestCase {
    func testResolveBankAccountIdMatchesExplicitOrIban() {
        let accounts = [
            BankAccountResponse(
                id: 7,
                name: "Gemeinsam Giro",
                ownerId: nil,
                startDate: "2026-01-01",
                endDate: nil,
                iban: "DE09000000000000000001"
            ),
            BankAccountResponse(
                id: 9,
                name: "Tagesgeld",
                ownerId: 1,
                startDate: "2026-01-01",
                endDate: nil,
                iban: nil
            ),
        ]

        XCTAssertEqual(
            ClassificationRuleSync.resolveBankAccountId(
                ledgerIBAN: "de09 0000 0000 0000 0000 01",
                destination: .shared,
                accounts: accounts
            ),
            7
        )
        XCTAssertEqual(
            ClassificationRuleSync.resolveBankAccountId(
                ledgerIBAN: nil,
                destination: .bankAccount(9),
                accounts: accounts
            ),
            9
        )
        XCTAssertNil(
            ClassificationRuleSync.resolveBankAccountId(
                ledgerIBAN: "DE99000000000000000099",
                destination: .shared,
                accounts: accounts
            )
        )
    }

    func testBackgroundSyncPushesPullsUpdatesAndDeletesSafely() async {
        let api = MockClassificationSyncAPI()
        let categories = [
            CategoryResponse(id: 1, name: "Lebensmittel", type: .expense, rank: 1),
            CategoryResponse(id: 2, name: "Freizeit", type: .expense, rank: 2),
        ]
        // Remote already has a rule created on another device (EDEKA -> Lebensmittel)
        await api.setRemoteRules([
            ClassificationRuleResponseDTO(
                id: 50,
                bankAccountId: 7,
                matchType: .merchant,
                matchValue: "edeka",
                amount: nil,
                currency: nil,
                categoryId: 1,
                budgetItemId: nil,
                ignored: false
            )
        ])

        var local = CategorizationProfile()
        local.merchantRules["rewe"] = .category(id: 1, name: "Lebensmittel")
        local.merchantLabels["rewe"] = "REWE"

        // First sync: pushes REWE, pulls EDEKA
        let afterFirst = await ClassificationRuleSync.sync(
            accountId: 7,
            profile: local,
            api: api,
            categories: categories,
            budgets: []
        )
        XCTAssertFalse(afterFirst.failed)
        XCTAssertEqual(afterFirst.profile.merchantRules["edeka"], .category(id: 1, name: "Lebensmittel"))
        XCTAssertEqual(afterFirst.profile.merchantRules["rewe"], .category(id: 1, name: "Lebensmittel"))
        let createdCount = await api.createdRequests.count
        XCTAssertEqual(createdCount, 1)

        // Second sync after local edit (REWE -> Freizeit) and local delete (remove EDEKA)
        var edited = afterFirst.profile
        edited.merchantRules["rewe"] = .category(id: 2, name: "Freizeit")
        edited.merchantRules.removeValue(forKey: "edeka")
        edited.merchantLabels.removeValue(forKey: "edeka")

        let afterSecond = await ClassificationRuleSync.sync(
            accountId: 7,
            profile: edited,
            api: api,
            categories: categories,
            budgets: []
        )
        XCTAssertFalse(afterSecond.failed)
        let deleted = await api.deletedIDs
        let replaced = await api.replacedRequests
        XCTAssertEqual(deleted, [50])
        XCTAssertEqual(replaced.count, 1)
        XCTAssertEqual(replaced[0].1.categoryId, 2)
    }

    func testOfflineSyncLeavesLocalProfileUntouched() async {
        let api = MockClassificationSyncAPI()
        await api.setFailFetches(true)
        var local = CategorizationProfile()
        local.merchantRules["rewe"] = .ignored

        let result = await ClassificationRuleSync.sync(
            accountId: 7,
            profile: local,
            api: api,
            categories: [],
            budgets: []
        )
        XCTAssertTrue(result.failed)
        XCTAssertEqual(result.profile, local)
    }

    @MainActor
    func testEnsureBankAccountCreatesNewAccountFromStatementIBAN() async throws {
        let api = MockClassificationSyncAPI()
        await api.setPersons([PersonResponse(id: 3, name: "Alex", username: "alex", hasPassword: true)])
        let store = BudgetStore(api: api, onUnauthorized: {})
        await store.loadReferenceData()

        let sharedAccount = try await store.ensureBankAccount(
            iban: "de09 1203 0000 0000 0000 01",
            destination: .shared,
            preferredName: nil,
            startDate: "2026-10-01"
        )
        XCTAssertEqual(sharedAccount?.name, "DKB · Gemeinsam")
        XCTAssertNil(sharedAccount?.ownerId)
        XCTAssertEqual(sharedAccount?.iban, "DE09120300000000000001")
        XCTAssertEqual(sharedAccount?.startDate, "2026-10-01")

        // Calling again with same IBAN reuses the account without a second POST
        let reused = try await store.ensureBankAccount(
            iban: "DE09120300000000000001",
            destination: .shared,
            preferredName: "Ignored",
            startDate: "2026-10-01"
        )
        XCTAssertEqual(reused?.id, sharedAccount?.id)
        let createdCount = await api.createdAccounts.count
        XCTAssertEqual(createdCount, 1)

        // Personal destination assigns ownerId and respects preferred name
        let personalAccount = try await store.ensureBankAccount(
            iban: "DE11120300000000000002",
            destination: .person(3),
            preferredName: "Mein Giro",
            startDate: "2026-11-01"
        )
        XCTAssertEqual(personalAccount?.name, "Mein Giro")
        XCTAssertEqual(personalAccount?.ownerId, 3)
        XCTAssertEqual(personalAccount?.iban, "DE11120300000000000002")
    }

    @MainActor
    func testEnsureBankAccountAttachesIBANToExistingAccountAndHandlesConflict() async throws {
        let api = MockClassificationSyncAPI()
        let existing = BankAccountResponse(
            id: 42,
            name: "Gemeinschaftskonto",
            ownerId: nil,
            startDate: "2025-01-01",
            endDate: nil,
            iban: nil
        )
        let remoteConflictAccount = BankAccountResponse(
            id: 77,
            name: "DKB · Gemeinsam",
            ownerId: nil,
            startDate: "2026-01-01",
            endDate: nil,
            iban: "DE89120300000000000077"
        )
        await api.setAccounts([existing])

        let store = BudgetStore(api: api, onUnauthorized: {})
        await store.loadReferenceData()

        // Selecting an existing account without IBAN attaches the detected IBAN via PUT
        let attached = try await store.ensureBankAccount(
            iban: "DE02 1203 0000 0000 0000 42",
            destination: .bankAccount(42),
            preferredName: nil,
            startDate: "2026-12-01"
        )
        XCTAssertEqual(attached?.id, 42)
        XCTAssertEqual(attached?.iban, "DE02120300000000000042")
        let updatedCount = await api.updatedAccounts.count
        XCTAssertEqual(updatedCount, 1)

        // If another device already created the IBAN on the server (409), reload and link to it
        let linked = try XCTUnwrap(attached)
        await api.setAccounts([linked, remoteConflictAccount])
        await api.setConflictNextAccountCreate(true)
        let recovered = try await store.ensureBankAccount(
            iban: "DE89120300000000000077",
            destination: .shared,
            preferredName: nil,
            startDate: "2026-12-01"
        )
        XCTAssertEqual(recovered?.id, 77)
    }
}

extension ClassificationRuleSyncTests {
    private func remote(_ category: Int64) -> ClassificationRuleResponseDTO {
        .init(
            id: 5, bankAccountId: 7, matchType: .merchant, matchValue: "example",
            amount: nil, currency: nil, categoryId: category, budgetItemId: nil, ignored: false)
    }

    func testOtherDeviceEditAndDeletionSurviveRepeatedSync() async throws {
        let api = MockClassificationSyncAPI()
        await api.setRemoteRules([remote(1)])
        let first = await ClassificationRuleSync.sync(accountId: 7, profile: .init(), api: api, categories: [], budgets: [])
        let saved = try JSONDecoder().decode(CategorizationProfile.self, from: JSONEncoder().encode(first.profile))
        await api.setRemoteRules([remote(2)])
        let second = await ClassificationRuleSync.sync(accountId: 7, profile: saved, api: api, categories: [], budgets: [])
        XCTAssertFalse(second.conflict)
        XCTAssertEqual(second.profile.merchantRules["example"], .category(id: 2, name: "Kategorie #2"))
        await api.setRemoteRules([])
        let third = await ClassificationRuleSync.sync(accountId: 7, profile: second.profile, api: api, categories: [], budgets: [])
        XCTAssertTrue(third.profile.merchantRules.isEmpty)
        let fourth = await ClassificationRuleSync.sync(accountId: 7, profile: third.profile, api: api, categories: [], budgets: [])
        XCTAssertEqual(fourth.profile, third.profile)
        let writes = await api.createdRequests.count + api.replacedRequests.count
        XCTAssertEqual(writes, 0)
    }

    func testConcurrentLocalDeleteDoesNotEraseRemoteEdit() async {
        let api = MockClassificationSyncAPI()
        await api.setRemoteRules([remote(1)])
        var first = await ClassificationRuleSync.sync(accountId: 7, profile: .init(), api: api, categories: [], budgets: [])
        first.profile.merchantRules.removeAll()
        await api.setRemoteRules([remote(2)])
        let result = await ClassificationRuleSync.sync(accountId: 7, profile: first.profile, api: api, categories: [], budgets: [])
        XCTAssertTrue(result.conflict)
        XCTAssertEqual(result.profile.merchantRules["example"], .category(id: 2, name: "Kategorie #2"))
        let deletes = await api.deletedIDs
        XCTAssertTrue(deletes.isEmpty)
    }

    func testForeignCurrencyAmountDoesNotBecomeEuroRule() async {
        let api = MockClassificationSyncAPI()
        await api.setRemoteRules([
            .init(
                id: 1, bankAccountId: 7, matchType: .merchantAmount, matchValue: "example",
                amount: -10, currency: "USD", categoryId: nil, budgetItemId: nil, ignored: true)
        ])
        let first = await ClassificationRuleSync.sync(accountId: 7, profile: .init(), api: api, categories: [], budgets: [])
        XCTAssertEqual(first.profile.ruleCount, 0)
        _ = await ClassificationRuleSync.sync(accountId: 7, profile: first.profile, api: api, categories: [], budgets: [])
        let deletes = await api.deletedIDs
        let creates = await api.createdRequests
        XCTAssertTrue(deletes.isEmpty && creates.isEmpty)
    }

    @MainActor
    func testConflictingLinkedIBANCannotReceiveStatementRules() async throws {
        let api = MockClassificationSyncAPI()
        let accounts = [
            BankAccountResponse(id: 1, name: "First", ownerId: nil, startDate: nil, endDate: nil, iban: "DE09000000000000000001"),
            BankAccountResponse(id: 2, name: "Second", ownerId: nil, startDate: nil, endDate: nil, iban: "DE00000000000000000002"),
        ]
        await api.setAccounts(accounts)
        let store = BudgetStore(api: api, onUnauthorized: {})
        await store.loadReferenceData()
        XCTAssertEqual(
            ClassificationRuleSync.resolveBankAccountId(
                ledgerIBAN: accounts[0].iban, destination: .bankAccount(2), accounts: accounts), 1)
        XCTAssertNil(
            ClassificationRuleSync.resolveBankAccountId(
                ledgerIBAN: "DE00000000000000000003", destination: .bankAccount(2), accounts: accounts))
        do {
            _ = try await store.ensureBankAccount(
                iban: "DE00000000000000000003", destination: .bankAccount(2),
                preferredName: nil, startDate: "2026-01-01")
            XCTFail("Conflicting IBAN was accepted")
        } catch DKBStatement.Failure.account {}
        let writes = await api.updatedAccounts
        XCTAssertTrue(writes.isEmpty)
    }

    func testDirectionSkipsIncompatibleRuleAndFallsBack() {
        var profile = CategorizationProfile()
        profile.merchantRules["example"] = .category(id: 1, name: "Expense")
        profile.businessTypeRules["shop"] = .category(id: 2, name: "Income")
        let catalog: [Int64: CategoryResponse] = [
            1: .init(id: 1, name: "Expense", type: .expense, rank: 1),
            2: .init(id: 2, name: "Income", type: .income, rank: 2),
        ]
        func resolve(_ cents: Int64) -> CategoryAssignment? {
            TransactionCategorizer.resolve(
                key: "test", merchant: "Example",
                booking: DKBBooking(date: "2026-01-01", details: "Example", cents: cents),
                businessType: "Shop", profile: profile, categories: catalog)?.assignment
        }
        XCTAssertEqual(resolve(-100), profile.merchantRules["example"])
        XCTAssertEqual(resolve(100), profile.businessTypeRules["shop"])
        XCTAssertNil(resolve(0))
        profile.merchantRules["example"] = .ignored
        XCTAssertEqual(resolve(100), .ignored)
    }
}

extension ClassificationRuleSyncTests {
    func testFailedWriteRetriesAndUndoDeletesAcknowledgedRule() async {
        let api = MockClassificationSyncAPI()
        var local = CategorizationProfile()
        local.merchantRules["example"] = .ignored
        await api.setFailCreates(true)
        let failed = await ClassificationRuleSync.sync(accountId: 7, profile: local, api: api, categories: [], budgets: [])
        XCTAssertTrue(failed.failed)
        XCTAssertEqual(failed.profile.merchantRules, local.merchantRules)
        XCTAssertNil(failed.profile.syncedRules)
        await api.setFailCreates(false)
        var retry = await ClassificationRuleSync.sync(accountId: 7, profile: failed.profile, api: api, categories: [], budgets: [])
        XCTAssertFalse(retry.failed)
        XCTAssertEqual(retry.profile.syncedRules?.count, 1)
        retry.profile.restoreEdits(from: .init())
        let undone = await ClassificationRuleSync.sync(accountId: 7, profile: retry.profile, api: api, categories: [], budgets: [])
        XCTAssertEqual(undone.profile.ruleCount, 0)
        let deleted = await api.deletedIDs
        XCTAssertEqual(deleted, [100])
    }

    func testOfflineImportPersistsLinkIntentAndDestinationWithBookings() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("ledger")
        var profile = CategorizationProfile()
        profile.destination = .person(3)
        let draft = DKBLedger(
            iban: "DE09000000000000000001",
            bookings: [
                DKBBooking(date: "2026-03-01", details: "Example", cents: -100).identified()
            ])
        _ = try DKBLedger.saveImport(nil, draft: draft, profile: profile, name: "Example", file: file)
        let restored = try XCTUnwrap(DKBLedger.load(file))
        XCTAssertEqual(restored.profile?.pendingBankAccountLink, true)
        XCTAssertEqual(restored.profile?.pendingBankAccountName, "Example")
        XCTAssertEqual(restored.profile?.destination, .person(3))
        XCTAssertEqual(restored.bookings, draft.bookings)
    }
}
