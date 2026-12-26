/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.dto

import java.math.BigDecimal

data class MonthlyCostSplitResponse(
    val totalHouseholdIncome: BigDecimal,
    val totalHouseholdIncomeRecurring: BigDecimal,
    val totalHouseholdExpenditure: BigDecimal,
    val sharedHouseholdExpenditureTotal: BigDecimal,
    val sharedHouseholdDueExpensesTotal: BigDecimal,
    val personalHouseholdDueExpensesTotal: BigDecimal,
    val sharedHouseholdReserveShare: BigDecimal,
    val sharedHouseholdBudgetBalanceWithoutOneTimeIncome: BigDecimal,
    val budgetPerPerson: BigDecimal,
    val costSplit: List<PersonCostSplitResponse>,
)
