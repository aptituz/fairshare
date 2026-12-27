/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.repo

import com.fairshare.model.ClassificationRule
import com.fairshare.model.RuleMatchType
import org.springframework.data.jpa.repository.JpaRepository

interface ClassificationRuleRepository : JpaRepository<ClassificationRule, Long> {
    fun findAllByBankAccountIdOrderByIdAsc(bankAccountId: Long): List<ClassificationRule>

    fun findByBankAccountIdAndId(
        bankAccountId: Long,
        id: Long,
    ): ClassificationRule?

    fun findByBankAccountIdAndMatchTypeAndMatchValue(
        bankAccountId: Long,
        matchType: RuleMatchType,
        matchValue: String,
    ): ClassificationRule?

    fun existsByBankAccountIdAndBudgetItemIdIsNotNull(bankAccountId: Long): Boolean
}
