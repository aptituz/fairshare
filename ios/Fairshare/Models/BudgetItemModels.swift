// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

extension BudgetFrequency {
    static var selectableCases: [BudgetFrequency] {
        [.monthly, .oneTime, .quarterly, .halfYearly, .yearly]
    }

    var displayLabel: String {
        switch self {
        case .monthly:
            return "Monatlich"
        case .oneTime:
            return "Einmalig"
        case .quarterly:
            return "Quartalsweise"
        case .halfYearly:
            return "Halbjährlich"
        case .yearly:
            return "Jährlich"
        case .unknown:
            return "Unbekannt"
        }
    }

    var perPeriodSuffix: String? {
        switch self {
        case .quarterly:
            return "pro Quartal"
        case .halfYearly:
            return "pro Halbjahr"
        case .yearly:
            return "pro Jahr"
        case .monthly, .oneTime, .unknown:
            return nil
        }
    }

    var supportsDueDate: Bool {
        switch self {
        case .quarterly, .halfYearly, .yearly:
            return true
        case .monthly, .oneTime, .unknown:
            return false
        }
    }
}

struct BudgetItemResponse: Codable, Equatable, Identifiable, Sendable {
    let id: Int64?
    let name: String
    let amount: Decimal
    let type: BudgetItemType
    let frequency: BudgetFrequency
    let monthlyAmount: Decimal
    let planned: Bool
    let suspendedForMonth: Bool
    let categoryCorrection: Bool
    let startDate: String
    let endDate: String?
    let dueDate: String?
    let nextDueMonth: String?
    let previousBudgetItemId: Int64?
    let rootBudgetItemId: Int64?
    let categoryId: Int64?
    let personId: Int64?

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case amount
        case type
        case frequency
        case monthlyAmount
        case planned
        case suspendedForMonth
        case categoryCorrection
        case startDate
        case endDate
        case dueDate
        case nextDueMonth
        case previousBudgetItemId
        case rootBudgetItemId
        case categoryId
        case personId
    }

    init(
        id: Int64?,
        name: String,
        amount: Decimal,
        type: BudgetItemType,
        frequency: BudgetFrequency,
        monthlyAmount: Decimal,
        planned: Bool,
        suspendedForMonth: Bool = false,
        categoryCorrection: Bool = false,
        startDate: String,
        endDate: String? = nil,
        dueDate: String? = nil,
        nextDueMonth: String? = nil,
        previousBudgetItemId: Int64? = nil,
        rootBudgetItemId: Int64? = nil,
        categoryId: Int64? = nil,
        personId: Int64? = nil
    ) {
        self.id = id
        self.name = name
        self.amount = amount
        self.type = type
        self.frequency = frequency
        self.monthlyAmount = monthlyAmount
        self.planned = planned
        self.suspendedForMonth = suspendedForMonth
        self.categoryCorrection = categoryCorrection
        self.startDate = startDate
        self.endDate = endDate
        self.dueDate = dueDate
        self.nextDueMonth = nextDueMonth
        self.previousBudgetItemId = previousBudgetItemId
        self.rootBudgetItemId = rootBudgetItemId
        self.categoryId = categoryId
        self.personId = personId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(Int64.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.amount = try container.decode(Decimal.self, forKey: .amount)
        self.type = try container.decode(BudgetItemType.self, forKey: .type)
        self.frequency = try container.decode(BudgetFrequency.self, forKey: .frequency)
        self.monthlyAmount = try container.decode(Decimal.self, forKey: .monthlyAmount)
        self.planned = try container.decodeIfPresent(Bool.self, forKey: .planned) ?? true
        self.suspendedForMonth = try container.decodeIfPresent(Bool.self, forKey: .suspendedForMonth) ?? false
        self.categoryCorrection = try container.decodeIfPresent(Bool.self, forKey: .categoryCorrection) ?? false
        self.startDate = try container.decode(String.self, forKey: .startDate)
        self.endDate = try container.decodeIfPresent(String.self, forKey: .endDate)
        self.dueDate = try container.decodeIfPresent(String.self, forKey: .dueDate)
        self.nextDueMonth = try container.decodeIfPresent(String.self, forKey: .nextDueMonth)
        self.previousBudgetItemId = try container.decodeIfPresent(Int64.self, forKey: .previousBudgetItemId)
        self.rootBudgetItemId = try container.decodeIfPresent(Int64.self, forKey: .rootBudgetItemId)
        self.categoryId = try container.decodeIfPresent(Int64.self, forKey: .categoryId)
        self.personId = try container.decodeIfPresent(Int64.self, forKey: .personId)
    }

    var hasDueDates: Bool {
        guard let dueDate, !dueDate.isEmpty else { return false }
        return frequency.supportsDueDate
    }

    var frequencyHint: String? {
        guard let suffix = frequency.perPeriodSuffix else { return nil }
        return "\(FairshareCurrencyFormatter.format(amount)) \(suffix)"
    }
}

struct BudgetItemHistoryEntryResponse: Codable, Equatable, Identifiable, Sendable {
    let id: Int64?
    let amount: Decimal
    let frequency: BudgetFrequency
    let startDate: String
    let endDate: String?
    let rootBudgetItemId: Int64?
    let personId: Int64?
    let isSuspension: Bool
    let suspensionId: Int64?

    private enum CodingKeys: String, CodingKey {
        case id
        case amount
        case frequency
        case startDate
        case endDate
        case rootBudgetItemId
        case personId
        case isSuspension
        case suspension
        case suspensionId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(Int64.self, forKey: .id)
        self.amount = try container.decode(Decimal.self, forKey: .amount)
        self.frequency = try container.decode(BudgetFrequency.self, forKey: .frequency)
        self.startDate = try container.decode(String.self, forKey: .startDate)
        self.endDate = try container.decodeIfPresent(String.self, forKey: .endDate)
        self.rootBudgetItemId = try container.decodeIfPresent(Int64.self, forKey: .rootBudgetItemId)
        self.personId = try container.decodeIfPresent(Int64.self, forKey: .personId)
        if let value = try container.decodeIfPresent(Bool.self, forKey: .isSuspension) {
            self.isSuspension = value
        } else if let value = try container.decodeIfPresent(Bool.self, forKey: .suspension) {
            self.isSuspension = value
        } else {
            self.isSuspension = false
        }
        self.suspensionId = try container.decodeIfPresent(Int64.self, forKey: .suspensionId)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encode(amount, forKey: .amount)
        try container.encode(frequency, forKey: .frequency)
        try container.encode(startDate, forKey: .startDate)
        try container.encodeIfPresent(endDate, forKey: .endDate)
        try container.encodeIfPresent(rootBudgetItemId, forKey: .rootBudgetItemId)
        try container.encodeIfPresent(personId, forKey: .personId)
        try container.encode(isSuspension, forKey: .isSuspension)
        try container.encodeIfPresent(suspensionId, forKey: .suspensionId)
    }

    var stableId: String {
        if isSuspension {
            return "suspension-\(suspensionId ?? id ?? 0)-\(startDate)"
        }
        return "item-\(id ?? 0)-\(startDate)"
    }

    var canDelete: Bool {
        if isSuspension {
            return suspensionId != nil
        }
        guard let id, let rootBudgetItemId else { return false }
        return id != rootBudgetItemId
    }
}

struct BudgetItemDueDatesResponse: Codable, Equatable, Sendable {
    let budgetItemId: Int64
    let dueDates: [String]
}

struct CreateBudgetItemRequest: Codable, Equatable, Sendable {
    let name: String
    let amount: Decimal
    let type: BudgetItemType
    let categoryId: Int64?
    let personId: Int64?
    let frequency: BudgetFrequency?
    let planned: Bool?
    let startDate: String?
    let endDate: String?
    let dueDate: String?
}

struct UpdateBudgetItemRequest: Codable, Equatable, Sendable {
    let name: String
    let amount: Decimal
    let categoryId: Int64?
    let personId: Int64?
    let frequency: BudgetFrequency?
    let planned: Bool?
    let startDate: String?
    let endDate: String?
    let dueDate: String?
}

struct BudgetItemOverrideRequest: Codable, Equatable, Sendable {
    let month: String
    let amount: Decimal
}

struct BudgetItemValueChangeRequest: Codable, Equatable, Sendable {
    let amount: Decimal
    let startMonth: String
    let endMonth: String?
}

struct SuspendBudgetItemRequest: Codable, Equatable, Sendable {
    let startMonth: String
    let endMonth: String?
}

struct ResumeBudgetItemRequest: Codable, Equatable, Sendable {
    let startMonth: String
}

struct CategoryCorrectionRequest: Codable, Equatable, Sendable {
    let categoryId: Int64
    let month: String
    let actualAmount: Decimal
    let personId: Int64?
}
