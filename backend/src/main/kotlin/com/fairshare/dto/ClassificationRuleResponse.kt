/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.dto

import com.fairshare.model.RuleMatchType
import java.math.BigDecimal

data class ClassificationRuleResponse(
    val id: Long,
    val bankAccountId: Long,
    val matchType: RuleMatchType,
    val matchValue: String,
    val amount: BigDecimal? = null,
    val currency: String? = null,
    val categoryId: Long? = null,
    val budgetItemId: Long? = null,
    val ignored: Boolean = false,
)
