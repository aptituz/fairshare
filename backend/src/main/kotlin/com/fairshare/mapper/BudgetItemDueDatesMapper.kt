/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.mapper

import com.fairshare.dto.BudgetItemDueDatesResponse
import com.fairshare.model.BudgetItem

fun BudgetItem.toDueDatesResponse(dueDates: List<String>): BudgetItemDueDatesResponse =
    BudgetItemDueDatesResponse(
        budgetItemId = id ?: 0,
        dueDates = dueDates,
    )
