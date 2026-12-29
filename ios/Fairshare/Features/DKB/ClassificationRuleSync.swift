// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum ClassificationRuleSync {
    static func resolveBankAccountId(
        ledgerIBAN: String?,
        destination: StatementDestination,
        accounts: [BankAccountResponse]
    ) -> Int64? {
        if let ledgerIBAN {
            let normalized = ledgerIBAN.filter { !$0.isWhitespace }.uppercased()
            guard !normalized.isEmpty else { return nil }
            return accounts.first { $0.normalizedIBAN == normalized }?.id
        }
        guard case let .bankAccount(id) = destination else { return nil }
        return accounts.first { $0.id == id }?.id
    }

    static func normalizedText(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .lowercased()
    }

    static func cents(from amount: Decimal) -> Int64 {
        let scaled = (amount as NSDecimalNumber).multiplying(byPowerOf10: 2)
        return scaled.rounding(accordingToBehavior: nil).int64Value
    }

    static func fingerprint(
        matchType: ClassificationRuleMatchType,
        matchValue: String,
        amount: Decimal? = nil,
        currency: String? = nil
    ) -> String {
        switch matchType {
        case .merchantAmount:
            let cur = (currency ?? "EUR").uppercased()
            let signedCents = amount.map(cents(from:)) ?? 0
            return "\(matchType.rawValue)|\(cur)|\(signedCents)|\(normalizedText(matchValue))"
        case .counterpartyIban, .creditorId:
            let compact = matchValue.filter { !$0.isWhitespace }.uppercased()
            return "\(matchType.rawValue)|\(compact)"
        case .merchant, .businessType:
            return "\(matchType.rawValue)|\(normalizedText(matchValue))"
        }
    }

    static func localRules(from profile: CategorizationProfile) -> [String: ClassificationRuleRequestDTO] {
        var result: [String: ClassificationRuleRequestDTO] = [:]

        for (_, rule) in profile.amountRules ?? [:] {
            let amount = Decimal(rule.cents) / 100
            let dto = makeRequest(
                matchType: .merchantAmount,
                matchValue: rule.merchant,
                amount: amount,
                currency: "EUR",
                assignment: rule.assignment
            )
            let key = fingerprint(matchType: .merchantAmount, matchValue: rule.merchant, amount: amount, currency: "EUR")
            result[key] = dto
        }

        for (rawKey, assignment) in profile.identifierRules ?? [:] {
            if rawKey.hasPrefix("IBAN:") {
                let iban = String(rawKey.dropFirst(5))
                let dto = makeRequest(matchType: .counterpartyIban, matchValue: iban, assignment: assignment)
                result[fingerprint(matchType: .counterpartyIban, matchValue: iban)] = dto
            } else if rawKey.hasPrefix("ID:") {
                let creditor = String(rawKey.dropFirst(3))
                let dto = makeRequest(matchType: .creditorId, matchValue: creditor, assignment: assignment)
                result[fingerprint(matchType: .creditorId, matchValue: creditor)] = dto
            }
        }

        for (key, assignment) in profile.merchantRules {
            let label = profile.merchantLabels[key] ?? key
            let dto = makeRequest(matchType: .merchant, matchValue: label, assignment: assignment)
            result[fingerprint(matchType: .merchant, matchValue: label)] = dto
        }

        for (key, assignment) in profile.businessTypeRules {
            let label = profile.businessTypeLabels[key] ?? key
            let dto = makeRequest(matchType: .businessType, matchValue: label, assignment: assignment)
            result[fingerprint(matchType: .businessType, matchValue: label)] = dto
        }

        return result
    }

    struct Result: Sendable {
        var profile: CategorizationProfile
        var failed = false
        var conflict = false
    }

    private static func indexedRules(_ remoteList: [ClassificationRuleResponseDTO], accountId: Int64) -> [String:
        ClassificationRuleResponseDTO]
    {
        var server: [String: ClassificationRuleResponseDTO] = [:]
        for rule in remoteList where rule.bankAccountId == accountId {
            // DKB ledgers store EUR cents. Leave foreign-currency rules untouched.
            if rule.matchType == .merchantAmount && rule.currency?.uppercased() != "EUR" { continue }
            let key = fingerprint(
                matchType: rule.matchType, matchValue: rule.matchValue,
                amount: rule.amount, currency: rule.currency)
            server[key] = rule
        }

        return server
    }

    private static func applyServerChange(
        _ remote: ClassificationRuleResponseDTO?, edit: ClassificationRuleRequestDTO?,
        localChanged: Bool, target: CategoryAssignment?, result: inout Result
    ) {
        if localChanged && (edit != nil || remote != nil) { result.conflict = true }
        if let remote, let target {
            if let edit { remove(edit, from: &result.profile) }
            applyRemoteRule(remote, assignment: target, to: &result.profile)
        } else if let edit {
            remove(edit, from: &result.profile)
        }
    }

    static func sync(
        accountId: Int64,
        profile: CategorizationProfile,
        api: FairshareAPIProviding,
        categories: [CategoryResponse],
        budgets: [BudgetItemResponse]
    ) async -> Result {
        var result = Result(profile: profile)
        let remoteList: [ClassificationRuleResponseDTO]
        do {
            remoteList = try await api.fetchClassificationRules(accountId: accountId)
        } catch {
            result.failed = true
            return result
        }
        let sameAccount = profile.syncAccountID == nil || profile.syncAccountID == accountId
        let previous = sameAccount ? profile.syncedRules ?? [:] : [:]
        let legacy = sameAccount ? profile.syncedRuleIDs ?? [:] : [:]
        var snapshots = previous
        var legacyRemaining = legacy
        let local = localRules(from: profile)
        let server = indexedRules(remoteList, accountId: accountId)
        let keys = Set(local.keys).union(server.keys).union(previous.keys).union(legacy.keys)
        for key in keys.sorted() {
            if Task.isCancelled { break }
            let base = previous[key]
            let remote = server[key]
            let edit = local[key]
            let known = base != nil || legacy[key] != nil
            let localChanged = base.map { old in edit.map { !sameTarget($0, old) } ?? true } ?? (edit != nil)
            // A changed server record (including deletion or recreation) wins a tie.
            // Legacy ID-only snapshots cannot prove that a differing local target is newer.
            let remoteChanged = base != remote || (legacy[key] != nil && remote == nil)
            do {
                if let remote, let edit, sameTarget(edit, remote) {
                    snapshots[key] = remote
                } else if remoteChanged {
                    let target = remote.flatMap { assignment(from: $0, categories: categories, budgets: budgets) }
                    applyServerChange(remote, edit: edit, localChanged: localChanged, target: target, result: &result)
                    snapshots[key] = remote
                } else if let edit {
                    if let remote {
                        snapshots[key] = try await api.replaceClassificationRule(accountId: accountId, id: remote.id, edit)
                    } else if !known {
                        snapshots[key] = try await api.createClassificationRule(accountId: accountId, edit)
                    }
                } else if let remote {
                    try await api.deleteClassificationRule(accountId: accountId, id: remote.id)
                    snapshots[key] = nil
                }
                legacyRemaining[key] = nil
            } catch {
                // Commit successful keys while retaining the failed key's baseline for retry.
                result.failed = true
            }
        }
        result.profile.syncedRules = snapshots.isEmpty ? nil : snapshots
        result.profile.syncedRuleIDs = legacyRemaining.isEmpty ? nil : legacyRemaining
        result.profile.syncAccountID = accountId
        return result
    }

    private static func remove(_ rule: ClassificationRuleRequestDTO, from profile: inout CategorizationProfile) {
        let key = TransactionCategorizer.normalizedKey(rule.matchValue)
        switch rule.matchType {
        case .merchant:
            profile.merchantRules[key] = nil
            profile.merchantLabels[key] = nil
        case .businessType:
            profile.businessTypeRules[key] = nil
            profile.businessTypeLabels[key] = nil
        case .counterpartyIban: profile.identifierRules?["IBAN:" + rule.matchValue] = nil
        case .creditorId: profile.identifierRules?["ID:" + rule.matchValue] = nil
        case .merchantAmount:
            if let amount = rule.amount {
                profile.amountRules?[MerchantAmountRule.key(rule.matchValue, cents(from: amount))] = nil
            }
        }
    }

    private static func makeRequest(
        matchType: ClassificationRuleMatchType,
        matchValue: String,
        amount: Decimal? = nil,
        currency: String? = nil,
        assignment: CategoryAssignment
    ) -> ClassificationRuleRequestDTO {
        switch assignment {
        case .ignored:
            return ClassificationRuleRequestDTO(
                matchType: matchType,
                matchValue: matchValue,
                amount: amount,
                currency: currency,
                ignored: true
            )
        case let .category(id, _):
            return ClassificationRuleRequestDTO(
                matchType: matchType,
                matchValue: matchValue,
                amount: amount,
                currency: currency,
                categoryId: id,
                ignored: false
            )
        case let .budgetItem(id, _, _, _):
            return ClassificationRuleRequestDTO(
                matchType: matchType,
                matchValue: matchValue,
                amount: amount,
                currency: currency,
                budgetItemId: id,
                ignored: false
            )
        }
    }

    private static func sameTarget(_ local: ClassificationRuleRequestDTO, _ remote: ClassificationRuleResponseDTO) -> Bool {
        local.ignored == remote.ignored
            && local.categoryId == remote.categoryId
            && local.budgetItemId == remote.budgetItemId
    }

    private static func assignment(
        from remote: ClassificationRuleResponseDTO,
        categories: [CategoryResponse],
        budgets: [BudgetItemResponse]
    ) -> CategoryAssignment? {
        if remote.ignored { return .ignored }
        if let categoryId = remote.categoryId {
            let name = categories.first(where: { $0.id == categoryId })?.name ?? "Kategorie #\(categoryId)"
            return .category(id: categoryId, name: name)
        }
        if let budgetItemId = remote.budgetItemId {
            let match = budgets.first(where: { $0.stableCategorizationId == budgetItemId || $0.id == budgetItemId })
            let name = match?.name ?? "Posten #\(budgetItemId)"
            let categoryName = match?.categoryId.flatMap { catId in
                categories.first(where: { $0.id == catId })?.name
            }
            return .budgetItem(
                id: budgetItemId,
                name: name,
                categoryId: match?.categoryId,
                categoryName: categoryName
            )
        }
        return nil
    }

    private static func applyRemoteRule(
        _ remote: ClassificationRuleResponseDTO,
        assignment: CategoryAssignment,
        to profile: inout CategorizationProfile
    ) {
        switch remote.matchType {
        case .merchantAmount:
            guard let amount = remote.amount else { return }
            let signedCents = cents(from: amount)
            let key = MerchantAmountRule.key(remote.matchValue, signedCents)
            var rules = profile.amountRules ?? [:]
            rules[key] = MerchantAmountRule(merchant: remote.matchValue, cents: signedCents, assignment: assignment)
            profile.amountRules = rules
        case .counterpartyIban:
            let compact = remote.matchValue.filter { !$0.isWhitespace }.uppercased()
            var rules = profile.identifierRules ?? [:]
            rules["IBAN:\(compact)"] = assignment
            profile.identifierRules = rules
        case .creditorId:
            let compact = remote.matchValue.filter { !$0.isWhitespace }.uppercased()
            var rules = profile.identifierRules ?? [:]
            rules["ID:\(compact)"] = assignment
            profile.identifierRules = rules
        case .merchant:
            let key = TransactionCategorizer.normalizedKey(remote.matchValue)
            profile.merchantRules[key] = assignment
            profile.merchantLabels[key] = remote.matchValue
        case .businessType:
            let key = TransactionCategorizer.normalizedKey(remote.matchValue)
            profile.businessTypeRules[key] = assignment
            profile.businessTypeLabels[key] = remote.matchValue
        }
    }
}
