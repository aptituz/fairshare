/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.dto

import com.fairshare.model.Frequency
import java.math.BigDecimal

data class IncomeItemSummary(
    val budgetItemId: Long?,
    val name: String,
    val monthlyAmount: BigDecimal,
    val frequency: Frequency,
)
