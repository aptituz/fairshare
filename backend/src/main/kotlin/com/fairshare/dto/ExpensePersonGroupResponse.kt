/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.dto

import java.math.BigDecimal

data class ExpensePersonGroupResponse(
    val personId: Long?,
    val personName: String,
    val total: BigDecimal,
    val categories: List<ExpenseCategoryGroupResponse>,
)
