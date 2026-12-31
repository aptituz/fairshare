// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import OSLog

protocol FairshareAPIProviding: Sendable {
    func baseURL() async -> URL
    func setBaseURL(_ url: URL) async
    func hasAccessToken() async -> Bool
    func supportsBankAccounts() async -> Bool

    // Auth
    func fetchAuthStatus() async throws -> AuthStatusResponse
    func setup(username: String, password: String) async throws -> AuthResponse
    func login(username: String, password: String) async throws -> AuthResponse
    func refreshAccessToken() async -> Bool
    func logout() async
    func fetchCurrentUser() async throws -> AuthUserResponse
    func changePassword(currentPassword: String, newPassword: String) async throws -> AuthResponse

    // Budget Analytics
    func fetchMonthlySummary(month: YearMonth) async throws -> MonthlySummaryResponse
    func fetchCostSplit(month: YearMonth) async throws -> MonthlyCostSplitResponse
    func fetchYearlySummary(year: Int) async throws -> YearlySummaryResponse
    func fetchYearlyExpenses(year: Int, personId: Int64?) async throws -> YearlyExpenseSummaryResponse

    // Categories
    func fetchCategories() async throws -> [CategoryResponse]
    func createCategory(_ request: CreateCategoryRequest) async throws -> CategoryResponse
    func updateCategory(id: Int64, _ request: UpdateCategoryRequest) async throws -> CategoryResponse
    func deleteCategory(id: Int64) async throws

    // Persons
    func fetchPersons() async throws -> [PersonResponse]
    func createPerson(_ request: CreatePersonRequest) async throws -> PersonResponse
    func updatePerson(id: Int64, _ request: UpdatePersonRequest) async throws -> PersonResponse
    func setPersonPassword(id: Int64, newPassword: String) async throws

    // Bank Accounts
    func fetchBankAccounts() async throws -> [BankAccountResponse]
    func createBankAccount(_ request: CreateBankAccountRequest) async throws -> BankAccountResponse
    func updateBankAccount(id: Int64, _ request: UpdateBankAccountRequest) async throws -> BankAccountResponse
    func deleteBankAccount(id: Int64) async throws

    // Transaction Classification Rules
    func fetchClassificationRules(accountId: Int64) async throws -> [ClassificationRuleResponseDTO]
    func createClassificationRule(
        accountId: Int64,
        _ request: ClassificationRuleRequestDTO
    ) async throws -> ClassificationRuleResponseDTO
    func replaceClassificationRule(
        accountId: Int64,
        id: Int64,
        _ request: ClassificationRuleRequestDTO
    ) async throws -> ClassificationRuleResponseDTO
    func deleteClassificationRule(accountId: Int64, id: Int64) async throws

    // Wealth
    func fetchWealthBalances(year: Int) async throws -> [BankAccountBalanceMonthResponse]
    func createBankAccountBalance(
        accountId: Int64,
        request: CreateBankAccountBalanceRequest
    ) async throws -> BankAccountBalanceResponse
    func createBankAccountBalancesBulk(
        _ request: CreateBankAccountBalancesRequest
    ) async throws -> [BankAccountBalanceResponse]
    func deleteBankAccountBalance(id: Int64) async throws

    // Budget Items
    func fetchBudgetItems(
        type: BudgetItemType?,
        month: YearMonth?,
        personId: Int64?,
        shared: Bool?
    ) async throws -> [BudgetItemResponse]
    func createBudgetItem(_ request: CreateBudgetItemRequest) async throws -> BudgetItemResponse
    func updateBudgetItem(id: Int64, _ request: UpdateBudgetItemRequest) async throws -> BudgetItemResponse
    func moveBudgetItem(id: Int64, personId: Int64?) async throws
    func deleteBudgetItem(id: Int64, unassign: Bool) async throws
    func overrideBudgetItemMonth(id: Int64, _ request: BudgetItemOverrideRequest) async throws -> BudgetItemResponse
    func changeBudgetItemValue(id: Int64, _ request: BudgetItemValueChangeRequest) async throws -> BudgetItemResponse
    func suspendBudgetItem(id: Int64, _ request: SuspendBudgetItemRequest) async throws -> BudgetItemResponse
    func resumeBudgetItem(id: Int64, _ request: ResumeBudgetItemRequest) async throws -> BudgetItemResponse
    func fetchBudgetItemHistory(id: Int64) async throws -> [BudgetItemHistoryEntryResponse]
    func deleteBudgetItemSuspension(id: Int64) async throws
    func fetchBudgetItemDueDates(id: Int64, year: Int) async throws -> BudgetItemDueDatesResponse
    func createCategoryCorrection(_ request: CategoryCorrectionRequest) async throws -> BudgetItemResponse?

    // Data Transfer
    func exportData() async throws -> Data
    func importData(_ payloadData: Data) async throws
}

extension FairshareAPIProviding {
    func supportsBankAccounts() async -> Bool { false }

    func fetchClassificationRules(accountId: Int64) async throws -> [ClassificationRuleResponseDTO] { [] }

    func createClassificationRule(
        accountId: Int64,
        _ request: ClassificationRuleRequestDTO
    ) async throws -> ClassificationRuleResponseDTO {
        throw APIError.httpError(
            statusCode: 404,
            message: nil,
            method: "POST",
            path: "/api/bank-accounts/\(accountId)/classification-rules",
            requestId: nil
        )
    }

    func replaceClassificationRule(
        accountId: Int64,
        id: Int64,
        _ request: ClassificationRuleRequestDTO
    ) async throws -> ClassificationRuleResponseDTO {
        throw APIError.httpError(
            statusCode: 404,
            message: nil,
            method: "PUT",
            path: "/api/bank-accounts/\(accountId)/classification-rules/\(id)",
            requestId: nil
        )
    }

    func deleteClassificationRule(accountId: Int64, id: Int64) async throws {}
}

actor FairshareAPIClient: FairshareAPIProviding {
    static let bankAccountsCapabilityHeader = "Fairshare-Capabilities"
    static let bankAccountsCapabilityToken = "bank-accounts.v1"
    private static let logger = Logger(subsystem: "online.schoenfeld.fairshare", category: "networking")
    private static let noRetryPaths: Set<String> = [
        "/api/auth/login",
        "/api/auth/setup",
        "/api/auth/refresh",
        "/api/auth/status",
    ]

    private static let defaultRefreshCookieName = "fairshare_refresh"
    private static let refreshCookieSendPaths: Set<String> = [
        "/api/auth/refresh",
        "/api/auth/logout",
    ]
    private static let refreshCookieReceivePaths: Set<String> = [
        "/api/auth/login",
        "/api/auth/setup",
        "/api/auth/refresh",
        "/api/auth/change-password",
        "/api/auth/logout",
    ]

    private struct CachedGETResponse {
        let etag: String
        let data: Data
    }

    private let transport: HTTPTransport
    private let tokenStore: TokenStoring
    private let refreshCookieStore: RefreshCookieStoring
    private var currentBaseURL: URL
    private var ongoingRefreshTask: Task<Bool, Never>?
    private var etagCache: [String: CachedGETResponse] = [:]
    private var bankAccountsSupported = false
    private var bankAccountsCollectionPath = "/api/bank-accounts"

    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(
        baseURL: URL,
        transport: HTTPTransport = URLSessionHTTPTransport(),
        tokenStore: TokenStoring = KeychainTokenStore(),
        refreshCookieStore: RefreshCookieStoring = KeychainRefreshCookieStore()
    ) {
        self.currentBaseURL = baseURL
        self.transport = transport
        self.tokenStore = tokenStore
        self.refreshCookieStore = refreshCookieStore
    }

    func baseURL() -> URL {
        currentBaseURL
    }

    func setBaseURL(_ url: URL) {
        if currentBaseURL != url {
            transport.clearCookies(for: currentBaseURL)
            refreshCookieStore.clearCookie()
            tokenStore.clearToken()
            etagCache.removeAll()
            bankAccountsSupported = false
            bankAccountsCollectionPath = "/api/bank-accounts"
            currentBaseURL = url
        }
    }

    func hasAccessToken() -> Bool {
        tokenStore.loadToken() != nil
    }

    func supportsBankAccounts() async -> Bool {
        bankAccountsSupported
    }

    // MARK: - Auth

    func fetchAuthStatus() async throws -> AuthStatusResponse {
        try await requestJSON(path: "/api/auth/status", method: "GET", skipAuth: true)
    }

    func setup(username: String, password: String) async throws -> AuthResponse {
        let response: AuthResponse = try await requestJSON(
            path: "/api/auth/setup",
            method: "POST",
            body: SetupPasswordRequest(username: username, password: password),
            skipAuth: true
        )
        tokenStore.saveToken(response.token)
        return response
    }

    func login(username: String, password: String) async throws -> AuthResponse {
        let response: AuthResponse = try await requestJSON(
            path: "/api/auth/login",
            method: "POST",
            body: AuthRequest(username: username, password: password),
            skipAuth: true
        )
        tokenStore.saveToken(response.token)
        return response
    }

    func refreshAccessToken() async -> Bool {
        if let existingTask = ongoingRefreshTask {
            return await existingTask.value
        }

        let task = Task<Bool, Never> { [transport, tokenStore, refreshCookieStore, currentBaseURL, decoder] in
            guard let url = Self.buildURL(baseURL: currentBaseURL, path: "/api/auth/refresh", queryItems: nil) else {
                tokenStore.clearToken()
                return false
            }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            Self.attachRefreshCookieIfPresent(
                to: &request,
                url: url,
                baseURL: currentBaseURL,
                store: refreshCookieStore,
                transport: transport
            )

            do {
                let (data, response) = try await transport.data(for: request)
                Self.handleRefreshCookie(from: response, url: url, store: refreshCookieStore)
                guard (200...299).contains(response.statusCode) else {
                    Self.logFailure(method: "POST", path: "/api/auth/refresh", response: response, phase: "refresh")
                    tokenStore.clearToken()
                    if response.statusCode == 401 || response.statusCode == 403 {
                        refreshCookieStore.clearCookie()
                    }
                    return false
                }
                let payload = try decoder.decode(AuthResponse.self, from: data)
                guard !payload.token.isEmpty else {
                    tokenStore.clearToken()
                    return false
                }
                tokenStore.saveToken(payload.token)
                return true
            } catch {
                Self.logger.warning("Fairshare token refresh failed: \(error.localizedDescription, privacy: .public)")
                tokenStore.clearToken()
                return false
            }
        }

        ongoingRefreshTask = task
        let result = await task.value
        ongoingRefreshTask = nil
        return result
    }

    func logout() async {
        defer {
            tokenStore.clearToken()
            refreshCookieStore.clearCookie()
            transport.clearCookies(for: currentBaseURL)
            etagCache.removeAll()
            bankAccountsSupported = false
            bankAccountsCollectionPath = "/api/bank-accounts"
        }
        do {
            try await requestEmpty(path: "/api/auth/logout", method: "POST", allowRefreshRetry: false)
        } catch {
            // Local session cleanup still logs the user out if backend logout fails.
        }
    }

    func fetchCurrentUser() async throws -> AuthUserResponse {
        let (data, response) = try await sendRequestWithResponse(
            RequestSpec(
                path: "/api/auth/me",
                method: "GET",
                extraHeaders: [Self.bankAccountsCapabilityHeader: Self.bankAccountsCapabilityToken]
            )
        )
        updateBankAccountsCapability(from: response)
        do {
            return try decoder.decode(AuthUserResponse.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    func changePassword(currentPassword: String, newPassword: String) async throws -> AuthResponse {
        let response: AuthResponse = try await requestJSON(
            path: "/api/auth/change-password",
            method: "POST",
            body: ChangePasswordRequest(currentPassword: currentPassword, newPassword: newPassword)
        )
        tokenStore.saveToken(response.token)
        return response
    }

    // MARK: - Budget Analytics

    func fetchMonthlySummary(month: YearMonth) async throws -> MonthlySummaryResponse {
        try await requestJSON(
            path: "/api/budget/monthly-summary",
            method: "GET",
            queryItems: [URLQueryItem(name: "month", value: month.apiString)]
        )
    }

    func fetchCostSplit(month: YearMonth) async throws -> MonthlyCostSplitResponse {
        try await requestJSON(
            path: "/api/budget/cost-split",
            method: "GET",
            queryItems: [URLQueryItem(name: "month", value: month.apiString)]
        )
    }

    func fetchYearlySummary(year: Int) async throws -> YearlySummaryResponse {
        try await requestJSON(
            path: "/api/budget/yearly-summary",
            method: "GET",
            queryItems: [URLQueryItem(name: "year", value: String(year))]
        )
    }

    func fetchYearlyExpenses(year: Int, personId: Int64?) async throws -> YearlyExpenseSummaryResponse {
        var items = [URLQueryItem(name: "year", value: String(year))]
        if let personId {
            items.append(URLQueryItem(name: "personId", value: String(personId)))
        }
        return try await requestJSON(
            path: "/api/budget/expenses/yearly",
            method: "GET",
            queryItems: items
        )
    }

    // MARK: - Categories

    func fetchCategories() async throws -> [CategoryResponse] {
        try await requestJSON(path: "/api/categories", method: "GET")
    }

    func createCategory(_ request: CreateCategoryRequest) async throws -> CategoryResponse {
        try await requestJSON(path: "/api/categories", method: "POST", body: request)
    }

    func updateCategory(id: Int64, _ request: UpdateCategoryRequest) async throws -> CategoryResponse {
        try await requestJSON(path: "/api/categories/\(id)", method: "PUT", body: request)
    }

    func deleteCategory(id: Int64) async throws {
        try await requestEmpty(path: "/api/categories/\(id)", method: "DELETE")
    }

    // MARK: - Persons

    func fetchPersons() async throws -> [PersonResponse] {
        try await requestJSON(path: "/api/persons", method: "GET")
    }

    func createPerson(_ request: CreatePersonRequest) async throws -> PersonResponse {
        try await requestJSON(path: "/api/persons", method: "POST", body: request)
    }

    func updatePerson(id: Int64, _ request: UpdatePersonRequest) async throws -> PersonResponse {
        try await requestJSON(path: "/api/persons/\(id)", method: "PUT", body: request)
    }

    func setPersonPassword(id: Int64, newPassword: String) async throws {
        let bodyData = try encoder.encode(SetPersonPasswordRequest(newPassword: newPassword))
        _ = try await sendRequest(
            RequestSpec(
                path: "/api/persons/\(id)/password",
                method: "POST",
                bodyData: bodyData
            )
        )
    }

    // MARK: - Bank Accounts

    private var bankAccountHeaders: [String: String] {
        bankAccountsSupported
            ? [Self.bankAccountsCapabilityHeader: Self.bankAccountsCapabilityToken]
            : [:]
    }

    private var bankAccountPath: String {
        bankAccountsSupported ? bankAccountsCollectionPath : "/api/savings-accounts"
    }

    func fetchBankAccounts() async throws -> [BankAccountResponse] {
        try await requestJSON(
            path: bankAccountPath,
            method: "GET",
            extraHeaders: bankAccountHeaders
        )
    }

    func createBankAccount(_ request: CreateBankAccountRequest) async throws -> BankAccountResponse {
        let payload =
            bankAccountsSupported
            ? request
            : CreateBankAccountRequest(
                name: request.name,
                ownerId: request.ownerId,
                startDate: request.startDate,
                endDate: request.endDate,
                iban: nil
            )
        return try await requestJSON(
            path: bankAccountPath,
            method: "POST",
            body: payload,
            extraHeaders: bankAccountHeaders
        )
    }

    func updateBankAccount(id: Int64, _ request: UpdateBankAccountRequest) async throws -> BankAccountResponse {
        let payload =
            bankAccountsSupported
            ? request
            : UpdateBankAccountRequest(
                name: request.name,
                ownerId: request.ownerId,
                startDate: request.startDate,
                endDate: request.endDate,
                iban: nil
            )
        return try await requestJSON(
            path: "\(bankAccountPath)/\(id)",
            method: "PUT",
            body: payload,
            extraHeaders: bankAccountHeaders
        )
    }

    func deleteBankAccount(id: Int64) async throws {
        try await requestEmpty(
            path: "\(bankAccountPath)/\(id)",
            method: "DELETE",
            extraHeaders: bankAccountHeaders
        )
    }

    // MARK: - Transaction Classification Rules

    func fetchClassificationRules(accountId: Int64) async throws -> [ClassificationRuleResponseDTO] {
        try await requestJSON(
            path: "\(bankAccountsCollectionPath)/\(accountId)/classification-rules",
            method: "GET",
            extraHeaders: [Self.bankAccountsCapabilityHeader: Self.bankAccountsCapabilityToken]
        )
    }

    func createClassificationRule(
        accountId: Int64,
        _ request: ClassificationRuleRequestDTO
    ) async throws -> ClassificationRuleResponseDTO {
        try await requestJSON(
            path: "\(bankAccountsCollectionPath)/\(accountId)/classification-rules",
            method: "POST",
            body: request,
            extraHeaders: [Self.bankAccountsCapabilityHeader: Self.bankAccountsCapabilityToken]
        )
    }

    func replaceClassificationRule(
        accountId: Int64,
        id: Int64,
        _ request: ClassificationRuleRequestDTO
    ) async throws -> ClassificationRuleResponseDTO {
        try await requestJSON(
            path: "\(bankAccountsCollectionPath)/\(accountId)/classification-rules/\(id)",
            method: "PUT",
            body: request,
            extraHeaders: [Self.bankAccountsCapabilityHeader: Self.bankAccountsCapabilityToken]
        )
    }

    func deleteClassificationRule(accountId: Int64, id: Int64) async throws {
        try await requestEmpty(
            path: "\(bankAccountsCollectionPath)/\(accountId)/classification-rules/\(id)",
            method: "DELETE",
            extraHeaders: [Self.bankAccountsCapabilityHeader: Self.bankAccountsCapabilityToken]
        )
    }

    // MARK: - Wealth

    func fetchWealthBalances(year: Int) async throws -> [BankAccountBalanceMonthResponse] {
        try await requestJSON(
            path: "/api/wealth/balances/monthly",
            method: "GET",
            queryItems: [URLQueryItem(name: "year", value: String(year))]
        )
    }

    func createBankAccountBalance(
        accountId: Int64,
        request: CreateBankAccountBalanceRequest
    ) async throws -> BankAccountBalanceResponse {
        try await requestJSON(
            path: "/api/wealth/accounts/\(accountId)/balances",
            method: "POST",
            body: request
        )
    }

    func createBankAccountBalancesBulk(
        _ request: CreateBankAccountBalancesRequest
    ) async throws -> [BankAccountBalanceResponse] {
        try await requestJSON(
            path: "/api/wealth/balances/bulk",
            method: "POST",
            body: request
        )
    }

    func deleteBankAccountBalance(id: Int64) async throws {
        try await requestEmpty(path: "/api/wealth/balances/\(id)", method: "DELETE")
    }

    // MARK: - Budget Items

    func fetchBudgetItems(
        type: BudgetItemType?,
        month: YearMonth?,
        personId: Int64? = nil,
        shared: Bool? = nil
    ) async throws -> [BudgetItemResponse] {
        var items: [URLQueryItem] = []
        if let type {
            items.append(URLQueryItem(name: "type", value: type.rawValue))
        }
        if let month {
            items.append(URLQueryItem(name: "month", value: month.apiString))
        }
        if let shared, shared {
            items.append(URLQueryItem(name: "shared", value: "true"))
        } else if let personId {
            items.append(URLQueryItem(name: "personId", value: String(personId)))
        }
        return try await requestJSON(
            path: "/api/budget-items",
            method: "GET",
            queryItems: items.isEmpty ? nil : items
        )
    }

    func createBudgetItem(_ request: CreateBudgetItemRequest) async throws -> BudgetItemResponse {
        try await requestJSON(path: "/api/budget-items", method: "POST", body: request)
    }

    func updateBudgetItem(id: Int64, _ request: UpdateBudgetItemRequest) async throws -> BudgetItemResponse {
        try await requestJSON(path: "/api/budget-items/\(id)", method: "PUT", body: request)
    }

    func moveBudgetItem(id: Int64, personId: Int64?) async throws {
        try await requestEmpty(
            path: "/api/budget-items/\(id)/budget",
            method: "PUT",
            queryItems: personId.map { [URLQueryItem(name: "personId", value: String($0))] }
        )
    }

    func deleteBudgetItem(id: Int64, unassign: Bool) async throws {
        try await requestEmpty(
            path: "/api/budget-items/\(id)", method: "DELETE",
            queryItems: unassign ? [URLQueryItem(name: "unassign", value: "true")] : nil
        )
    }

    func overrideBudgetItemMonth(
        id: Int64,
        _ request: BudgetItemOverrideRequest
    ) async throws -> BudgetItemResponse {
        try await requestJSON(
            path: "/api/budget-items/\(id)/month-override",
            method: "POST",
            body: request
        )
    }

    func changeBudgetItemValue(
        id: Int64,
        _ request: BudgetItemValueChangeRequest
    ) async throws -> BudgetItemResponse {
        try await requestJSON(
            path: "/api/budget-items/\(id)/value-change",
            method: "POST",
            body: request
        )
    }

    func suspendBudgetItem(
        id: Int64,
        _ request: SuspendBudgetItemRequest
    ) async throws -> BudgetItemResponse {
        try await requestJSON(
            path: "/api/budget-items/\(id)/suspend",
            method: "POST",
            body: request
        )
    }

    func resumeBudgetItem(
        id: Int64,
        _ request: ResumeBudgetItemRequest
    ) async throws -> BudgetItemResponse {
        try await requestJSON(
            path: "/api/budget-items/\(id)/resume",
            method: "POST",
            body: request
        )
    }

    func fetchBudgetItemHistory(id: Int64) async throws -> [BudgetItemHistoryEntryResponse] {
        try await requestJSON(path: "/api/budget-items/\(id)/history", method: "GET")
    }

    func deleteBudgetItemSuspension(id: Int64) async throws {
        try await requestEmpty(path: "/api/budget-items/suspensions/\(id)", method: "DELETE")
    }

    func fetchBudgetItemDueDates(id: Int64, year: Int) async throws -> BudgetItemDueDatesResponse {
        try await requestJSON(
            path: "/api/budget-items/\(id)/due-dates",
            method: "GET",
            queryItems: [URLQueryItem(name: "year", value: String(year))]
        )
    }

    func createCategoryCorrection(_ request: CategoryCorrectionRequest) async throws -> BudgetItemResponse? {
        let bodyData = try encoder.encode(request)
        let data = try await sendRequest(
            RequestSpec(
                path: "/api/budget-items/category-correction",
                method: "POST",
                bodyData: bodyData
            )
        )
        guard !data.isEmpty else {
            return nil
        }
        do {
            return try decoder.decode(BudgetItemResponse.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    // MARK: - Data Transfer

    func exportData() async throws -> Data {
        try await sendRequest(
            RequestSpec(
                path: "/api/data/export",
                method: "GET",
                extraHeaders: bankAccountHeaders
            )
        )
    }

    func importData(_ payloadData: Data) async throws {
        _ = try await sendRequest(
            RequestSpec(
                path: "/api/data/import",
                method: "POST",
                bodyData: payloadData
            )
        )
    }

    // MARK: - Request Execution

    private func requestJSON<Response: Decodable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem]? = nil,
        extraHeaders: [String: String] = [:],
        skipAuth: Bool = false,
        allowRefreshRetry: Bool = true
    ) async throws -> Response {
        let data = try await sendRequest(
            RequestSpec(
                path: path,
                method: method,
                queryItems: queryItems,
                extraHeaders: extraHeaders,
                skipAuth: skipAuth,
                allowRefreshRetry: allowRefreshRetry
            )
        )
        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    private func requestJSON<Body: Encodable, Response: Decodable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem]? = nil,
        body: Body,
        extraHeaders: [String: String] = [:],
        skipAuth: Bool = false,
        allowRefreshRetry: Bool = true
    ) async throws -> Response {
        let bodyData = try encoder.encode(body)
        let data = try await sendRequest(
            RequestSpec(
                path: path,
                method: method,
                queryItems: queryItems,
                bodyData: bodyData,
                extraHeaders: extraHeaders,
                skipAuth: skipAuth,
                allowRefreshRetry: allowRefreshRetry
            )
        )
        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    private func requestEmpty(
        path: String,
        method: String,
        queryItems: [URLQueryItem]? = nil,
        extraHeaders: [String: String] = [:],
        skipAuth: Bool = false,
        allowRefreshRetry: Bool = true
    ) async throws {
        _ = try await sendRequest(
            RequestSpec(
                path: path,
                method: method,
                queryItems: queryItems,
                extraHeaders: extraHeaders,
                skipAuth: skipAuth,
                allowRefreshRetry: allowRefreshRetry
            )
        )
    }

    private struct RequestSpec {
        let path: String
        let method: String
        var queryItems: [URLQueryItem]?
        var bodyData: Data?
        var extraHeaders: [String: String] = [:]
        var skipAuth: Bool = false
        var allowRefreshRetry: Bool = true
    }

    private func isCacheableGET(_ spec: RequestSpec) -> Bool {
        spec.method == "GET"
            && !spec.skipAuth
            && !spec.path.hasPrefix("/api/auth/")
            && spec.path != "/api/data/export"
    }

    private func updateETagCache(
        for spec: RequestSpec,
        cacheKey: String,
        response: HTTPURLResponse,
        data: Data
    ) {
        if isCacheableGET(spec) {
            if let etag = response.value(forHTTPHeaderField: "ETag"), !etag.isEmpty {
                etagCache[cacheKey] = CachedGETResponse(etag: etag, data: data)
            }
        } else if spec.method != "GET" {
            etagCache.removeAll()
        }
    }

    private func sendRequest(_ spec: RequestSpec) async throws -> Data {
        try await sendRequestWithResponse(spec).0
    }

    private func sendRequestWithResponse(_ spec: RequestSpec) async throws -> (Data, HTTPURLResponse) {
        let (baseRequest, url) = try buildRequest(for: spec)
        var request = baseRequest
        let cacheKey = url.absoluteString
        let cachedEntry = isCacheableGET(spec) ? etagCache[cacheKey] : nil
        if let cachedEntry {
            request.setValue(cachedEntry.etag, forHTTPHeaderField: "If-None-Match")
        }

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }

        if Self.refreshCookieReceivePaths.contains(spec.path) {
            Self.handleRefreshCookie(from: response, url: url, store: refreshCookieStore)
        }

        if response.statusCode == 304, let cachedEntry {
            return (cachedEntry.data, response)
        }

        if !(200...299).contains(response.statusCode) {
            Self.logFailure(
                method: spec.method,
                path: spec.path,
                response: response,
                phase: spec.allowRefreshRetry ? "initial" : "retry"
            )
        }

        if response.statusCode == 401,
            spec.allowRefreshRetry,
            !Self.noRetryPaths.contains(spec.path),
            await refreshAccessToken()
        {
            var retrySpec = spec
            retrySpec.allowRefreshRetry = false
            return try await sendRequestWithResponse(retrySpec)
        }

        guard (200...299).contains(response.statusCode) else {
            if response.statusCode == 409,
                let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                body["code"] as? String == "BUDGET_ITEM_ASSIGNED"
            {
                throw APIError.budgetItemAssigned
            }
            throw APIError.httpError(
                statusCode: response.statusCode,
                message: Self.extractErrorMessage(from: data),
                method: spec.method,
                path: spec.path,
                requestId: response.value(forHTTPHeaderField: "X-Request-ID")
            )
        }

        updateETagCache(for: spec, cacheKey: cacheKey, response: response, data: data)
        return (data, response)
    }

    private func updateBankAccountsCapability(from response: HTTPURLResponse) {
        let capabilityHeader = response.value(forHTTPHeaderField: Self.bankAccountsCapabilityHeader) ?? ""
        let advertised =
            capabilityHeader
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .contains(Self.bankAccountsCapabilityToken)
        let linkPath = Self.parseCollectionLinkPath(
            response.value(forHTTPHeaderField: "Link"),
            baseURL: currentBaseURL
        )
        if advertised, let linkPath {
            bankAccountsSupported = true
            bankAccountsCollectionPath = linkPath
        } else {
            bankAccountsSupported = false
            bankAccountsCollectionPath = "/api/bank-accounts"
        }
    }

    private static func parseCollectionLinkPath(_ linkHeader: String?, baseURL: URL) -> String? {
        guard let linkHeader,
            let match = linkHeader.firstMatch(of: #/<([^>]+)>;\s*rel="collection"/#)
        else {
            return nil
        }
        let candidate = String(match.1).trimmingCharacters(in: .whitespacesAndNewlines)
        guard candidate.hasPrefix("/"), !candidate.hasPrefix("//") else {
            return nil
        }
        let rawBasePath = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)?.path ?? ""
        let basePath = rawBasePath.hasSuffix("/") ? String(rawBasePath.dropLast()) : rawBasePath
        if !basePath.isEmpty, candidate.hasPrefix("\(basePath)/") {
            return String(candidate.dropFirst(basePath.count))
        }
        return candidate
    }

    private func buildRequest(for spec: RequestSpec) throws -> (URLRequest, URL) {
        guard let url = Self.buildURL(baseURL: currentBaseURL, path: spec.path, queryItems: spec.queryItems) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = spec.method
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let bodyData = spec.bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        if !spec.skipAuth, let token = tokenStore.loadToken(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        for (headerName, headerValue) in spec.extraHeaders {
            request.setValue(headerValue, forHTTPHeaderField: headerName)
        }

        if Self.refreshCookieSendPaths.contains(spec.path) {
            Self.attachRefreshCookieIfPresent(
                to: &request,
                url: url,
                baseURL: currentBaseURL,
                store: refreshCookieStore,
                transport: transport
            )
        }

        return (request, url)
    }

    // MARK: - Helpers

    private static func buildURL(baseURL: URL, path: String, queryItems: [URLQueryItem]?) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
        components.path = basePath + normalizedPath
        components.queryItems = queryItems?.isEmpty == false ? queryItems : nil
        return components.url
    }

    private static let maxErrorMessageLength = 240

    private static func extractErrorMessage(from data: Data) -> String? {
        guard !data.isEmpty else {
            return nil
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let message = json["message"] as? String
        {
            return sanitizeErrorMessage(message)
        }
        // Only inspect a bounded prefix for plain-text fallbacks to avoid loading huge error pages.
        let boundedData = data.prefix(4096)
        if let text = String(data: boundedData, encoding: .utf8) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowered = trimmed.lowercased()
            if lowered.hasPrefix("<!doctype")
                || lowered.hasPrefix("<html")
                || lowered.contains("<html")
                || lowered.contains("<body")
            {
                return nil
            }
            return sanitizeErrorMessage(trimmed)
        }
        return nil
    }

    private static func sanitizeErrorMessage(_ raw: String) -> String? {
        let collapsed =
            raw
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !collapsed.isEmpty else {
            return nil
        }
        if collapsed.count <= maxErrorMessageLength {
            return collapsed
        }
        return String(collapsed.prefix(maxErrorMessageLength)) + "…"
    }

    private static func attachRefreshCookieIfPresent(
        to request: inout URLRequest,
        url: URL,
        baseURL: URL,
        store: RefreshCookieStoring,
        transport: HTTPTransport
    ) {
        var cookie = store.loadCookie()
        if cookie == nil, let migrated = transport.migrateLegacyRefreshCookie(for: baseURL) {
            store.saveCookie(migrated)
            cookie = migrated
        }
        guard let cookie else {
            return
        }
        if cookie.isValid(for: url) {
            request.setValue(cookie.headerValue, forHTTPHeaderField: "Cookie")
        }
    }

    private static func handleRefreshCookie(
        from response: HTTPURLResponse,
        url: URL,
        store: RefreshCookieStoring
    ) {
        var stringHeaders: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            if let keyString = key as? String, let valueString = value as? String {
                stringHeaders[keyString] = valueString
            }
        }
        let parsedCookies = HTTPCookie.cookies(withResponseHeaderFields: stringHeaders, for: url)
        guard !parsedCookies.isEmpty else {
            return
        }
        let selected = parsedCookies.first(where: { $0.name == defaultRefreshCookieName }) ?? parsedCookies[0]
        let now = Date()
        let isExpired = selected.expiresDate.map { $0 <= now } ?? false
        if selected.value.isEmpty || isExpired {
            store.clearCookie()
            return
        }
        guard let host = url.host?.lowercased(), !host.isEmpty else {
            return
        }
        store.saveCookie(
            StoredRefreshCookie(
                name: selected.name,
                value: selected.value,
                host: host,
                isSecure: selected.isSecure,
                expiresAt: selected.expiresDate
            )
        )
    }

    // Never log credentials, cookies, bodies or query parameters.
    private static func logFailure(
        method: String,
        path: String,
        response: HTTPURLResponse,
        phase: String
    ) {
        let requestId = response.value(forHTTPHeaderField: "X-Request-ID") ?? "none"
        logger.warning(
            "Fairshare API request failed method=\(method, privacy: .public) path=\(path, privacy: .public) status=\(response.statusCode) requestId=\(requestId, privacy: .public) phase=\(phase, privacy: .public)"
        )
    }
}
