/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.dto

import com.fairshare.model.Frequency
import java.math.BigDecimal
import java.time.LocalDate

data class BudgetItemHistoryEntryResponse(
    val id: Long?,
    val amount: BigDecimal,
    val frequency: Frequency,
    val startDate: LocalDate,
    val endDate: LocalDate?,
    val rootBudgetItemId: Long?,
    val personId: Long?,
    val isSuspension: Boolean,
    val suspensionId: Long?,
)
