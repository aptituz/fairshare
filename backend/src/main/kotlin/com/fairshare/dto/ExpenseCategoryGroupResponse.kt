/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.dto

import java.math.BigDecimal

data class ExpenseCategoryGroupResponse(
    val categoryId: Long?,
    val categoryName: String,
    val rank: Int,
    val total: BigDecimal,
    val hasOneTimeOrDue: Boolean,
    val oneTimeDelta: BigDecimal,
    val items: List<ExpenseItemSummary>,
)
