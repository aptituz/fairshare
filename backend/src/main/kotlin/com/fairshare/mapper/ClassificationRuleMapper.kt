/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.mapper

import com.fairshare.dto.ClassificationRuleResponse
import com.fairshare.model.ClassificationRule
import com.fairshare.model.RuleMatchType
import org.springframework.stereotype.Component

@Component
class ClassificationRuleMapper {
    fun response(rule: ClassificationRule): ClassificationRuleResponse {
        val parts = if (rule.matchType == RuleMatchType.MERCHANT_AMOUNT) rule.matchValue.split(':', limit = 3) else null
        return ClassificationRuleResponse(
            id = requireNotNull(rule.id),
            bankAccountId = rule.bankAccountId,
            matchType = rule.matchType,
            matchValue = parts?.last() ?: rule.matchValue,
            currency = parts?.first(),
            amount = parts?.get(1)?.toBigDecimal(),
            categoryId = rule.categoryId,
            budgetItemId = rule.budgetItemId,
            ignored = rule.ignored,
        )
    }
}
