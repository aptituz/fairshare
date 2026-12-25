// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import OSLog

protocol FairshareAPIProviding: Sendable {
    func baseURL() async -> URL
    func setBaseURL(_ url: URL) async
    func hasAccessToken() async -> Bool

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

    // Savings Accounts
    func fetchSavingsAccounts() async throws -> [SavingsAccountResponse]
    func createSavingsAccount(_ request: CreateSavingsAccountRequest) async throws -> SavingsAccountResponse
    func updateSavingsAccount(id: Int64, _ request: UpdateSavingsAccountRequest) async throws -> SavingsAccountResponse
    func deleteSavingsAccount(id: Int64) async throws

    // Wealth
    func fetchWealthSummary(year: Int) async throws -> [SavingsAccountBalanceSummaryResponse]
    func fetchWealthBalances(year: Int) async throws -> [SavingsAccountBalanceMonthResponse]
    func createSavingsAccountBalance(
        accountId: Int64,
        request: CreateSavingsAccountBalanceRequest
    ) async throws -> SavingsAccountBalanceResponse
    func createSavingsAccountBalancesBulk(
        _ request: CreateSavingsAccountBalancesRequest
    ) async throws -> [SavingsAccountBalanceResponse]
    func deleteSavingsAccountBalance(id: Int64) async throws

    // Budget Items
    func fetchBudgetItems(type: BudgetItemType?, month: YearMonth?) async throws -> [BudgetItemResponse]
    func createBudgetItem(_ request: CreateBudgetItemRequest) async throws -> BudgetItemResponse
    func updateBudgetItem(id: Int64, _ request: UpdateBudgetItemRequest) async throws -> BudgetItemResponse
    func deleteBudgetItem(id: Int64) async throws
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

actor FairshareAPIClient: FairshareAPIProviding {
    private static let logger = Logger(subsystem: "online.schoenfeld.fairshare", category: "networking")
    private static let noRetryPaths: Set<String> = [
        "/api/auth/login",
        "/api/auth/setup",
        "/api/auth/refresh",
        "/api/auth/status",
    ]

    private let transport: HTTPTransport
    private let tokenStore: TokenStoring
    private var currentBaseURL: URL
    private var ongoingRefreshTask: Task<Bool, Never>?

    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(
        baseURL: URL,
        transport: HTTPTransport = URLSessionHTTPTransport(),
        tokenStore: TokenStoring = KeychainTokenStore()
    ) {
        self.currentBaseURL = baseURL
        self.transport = transport
        self.tokenStore = tokenStore
    }

    func baseURL() -> URL {
        currentBaseURL
    }

    func setBaseURL(_ url: URL) {
        if currentBaseURL != url {
            transport.clearCookies(for: currentBaseURL)
            tokenStore.clearToken()
            currentBaseURL = url
        }
    }

    func hasAccessToken() -> Bool {
        tokenStore.loadToken() != nil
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

        let task = Task<Bool, Never> { [transport, tokenStore, currentBaseURL, decoder] in
            guard let url = Self.buildURL(baseURL: currentBaseURL, path: "/api/auth/refresh", queryItems: nil) else {
                tokenStore.clearToken()
                return false
            }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            do {
                let (data, response) = try await transport.data(for: request)
                guard (200...299).contains(response.statusCode) else {
                    Self.logFailure(method: "POST", path: "/api/auth/refresh", response: response, phase: "refresh")
                    tokenStore.clearToken()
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
            transport.clearCookies(for: currentBaseURL)
        }
        do {
            try await requestEmpty(path: "/api/auth/logout", method: "POST", allowRefreshRetry: false)
        } catch {
            // Local session cleanup still logs the user out if backend logout fails.
        }
    }

    func fetchCurrentUser() async throws -> AuthUserResponse {
        try await requestJSON(path: "/api/auth/me", method: "GET")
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
            path: "/api/persons/\(id)/password",
            method: "POST",
            queryItems: nil,
            bodyData: bodyData,
            skipAuth: false,
            allowRefreshRetry: true
        )
    }

    // MARK: - Savings Accounts

    func fetchSavingsAccounts() async throws -> [SavingsAccountResponse] {
        try await requestJSON(path: "/api/savings-accounts", method: "GET")
    }

    func createSavingsAccount(_ request: CreateSavingsAccountRequest) async throws -> SavingsAccountResponse {
        try await requestJSON(path: "/api/savings-accounts", method: "POST", body: request)
    }

    func updateSavingsAccount(id: Int64, _ request: UpdateSavingsAccountRequest) async throws -> SavingsAccountResponse {
        try await requestJSON(path: "/api/savings-accounts/\(id)", method: "PUT", body: request)
    }

    func deleteSavingsAccount(id: Int64) async throws {
        try await requestEmpty(path: "/api/savings-accounts/\(id)", method: "DELETE")
    }

    // MARK: - Wealth

    func fetchWealthSummary(year: Int) async throws -> [SavingsAccountBalanceSummaryResponse] {
        try await requestJSON(
            path: "/api/wealth/summary",
            method: "GET",
            queryItems: [URLQueryItem(name: "year", value: String(year))]
        )
    }

    func fetchWealthBalances(year: Int) async throws -> [SavingsAccountBalanceMonthResponse] {
        try await requestJSON(
            path: "/api/wealth/balances/monthly",
            method: "GET",
            queryItems: [URLQueryItem(name: "year", value: String(year))]
        )
    }

    func createSavingsAccountBalance(
        accountId: Int64,
        request: CreateSavingsAccountBalanceRequest
    ) async throws -> SavingsAccountBalanceResponse {
        try await requestJSON(
            path: "/api/wealth/accounts/\(accountId)/balances",
            method: "POST",
            body: request
        )
    }

    func createSavingsAccountBalancesBulk(
        _ request: CreateSavingsAccountBalancesRequest
    ) async throws -> [SavingsAccountBalanceResponse] {
        try await requestJSON(
            path: "/api/wealth/balances/bulk",
            method: "POST",
            body: request
        )
    }

    func deleteSavingsAccountBalance(id: Int64) async throws {
        try await requestEmpty(path: "/api/wealth/balances/\(id)", method: "DELETE")
    }

    // MARK: - Budget Items

    func fetchBudgetItems(type: BudgetItemType?, month: YearMonth?) async throws -> [BudgetItemResponse] {
        var items: [URLQueryItem] = []
        if let type {
            items.append(URLQueryItem(name: "type", value: type.rawValue))
        }
        if let month {
            items.append(URLQueryItem(name: "month", value: month.apiString))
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

    func deleteBudgetItem(id: Int64) async throws {
        try await requestEmpty(path: "/api/budget-items/\(id)", method: "DELETE")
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
            path: "/api/budget-items/category-correction",
            method: "POST",
            queryItems: nil,
            bodyData: bodyData,
            skipAuth: false,
            allowRefreshRetry: true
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
            path: "/api/data/export",
            method: "GET",
            queryItems: nil,
            bodyData: nil,
            skipAuth: false,
            allowRefreshRetry: true
        )
    }

    func importData(_ payloadData: Data) async throws {
        _ = try await sendRequest(
            path: "/api/data/import",
            method: "POST",
            queryItems: nil,
            bodyData: payloadData,
            skipAuth: false,
            allowRefreshRetry: true
        )
    }

    // MARK: - Request Execution

    private func requestJSON<Response: Decodable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem]? = nil,
        skipAuth: Bool = false,
        allowRefreshRetry: Bool = true
    ) async throws -> Response {
        let data = try await sendRequest(
            path: path,
            method: method,
            queryItems: queryItems,
            bodyData: nil,
            skipAuth: skipAuth,
            allowRefreshRetry: allowRefreshRetry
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
        skipAuth: Bool = false,
        allowRefreshRetry: Bool = true
    ) async throws -> Response {
        let bodyData = try encoder.encode(body)
        let data = try await sendRequest(
            path: path,
            method: method,
            queryItems: queryItems,
            bodyData: bodyData,
            skipAuth: skipAuth,
            allowRefreshRetry: allowRefreshRetry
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
        skipAuth: Bool = false,
        allowRefreshRetry: Bool = true
    ) async throws {
        _ = try await sendRequest(
            path: path,
            method: method,
            queryItems: queryItems,
            bodyData: nil,
            skipAuth: skipAuth,
            allowRefreshRetry: allowRefreshRetry
        )
    }

    private func sendRequest(
        path: String,
        method: String,
        queryItems: [URLQueryItem]?,
        bodyData: Data?,
        skipAuth: Bool,
        allowRefreshRetry: Bool
    ) async throws -> Data {
        guard let url = Self.buildURL(baseURL: currentBaseURL, path: path, queryItems: queryItems) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        if !skipAuth, let token = tokenStore.loadToken(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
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

        if !(200...299).contains(response.statusCode) {
            Self.logFailure(
                method: method,
                path: path,
                response: response,
                phase: allowRefreshRetry ? "initial" : "retry"
            )
        }

        if response.statusCode == 401,
           allowRefreshRetry,
           !Self.noRetryPaths.contains(path)
        {
            let refreshed = await refreshAccessToken()
            if refreshed {
                return try await sendRequest(
                    path: path,
                    method: method,
                    queryItems: queryItems,
                    bodyData: bodyData,
                    skipAuth: skipAuth,
                    allowRefreshRetry: false
                )
            }
        }

        guard (200...299).contains(response.statusCode) else {
            throw APIError.httpError(
                statusCode: response.statusCode,
                message: Self.extractErrorMessage(from: data),
                method: method,
                path: path,
                requestId: response.value(forHTTPHeaderField: "X-Request-ID")
            )
        }

        return data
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

    private static func extractErrorMessage(from data: Data) -> String? {
        guard !data.isEmpty else {
            return nil
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let message = json["message"] as? String
        {
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        if let text = String(data: data, encoding: .utf8) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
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
