/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.service

import com.fairshare.dto.ClassificationInput
import com.fairshare.dto.ClassificationRuleRequest
import com.fairshare.dto.ClassificationRuleResponse
import com.fairshare.exception.BadRequestException
import com.fairshare.exception.ConflictException
import com.fairshare.exception.NotFoundException
import com.fairshare.mapper.ClassificationRuleMapper
import com.fairshare.model.BudgetItemType
import com.fairshare.model.ClassificationRule
import com.fairshare.model.RuleMatchType
import com.fairshare.repo.BankAccountRepository
import com.fairshare.repo.BudgetItemRepository
import com.fairshare.repo.CategoryRepository
import com.fairshare.repo.ClassificationRuleRepository
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional
import java.math.BigDecimal

@Service
@Transactional(readOnly = true)
class ClassificationRuleService(
    private val accounts: BankAccountRepository,
    private val rules: ClassificationRuleRepository,
    private val categories: CategoryRepository,
    private val items: BudgetItemRepository,
    private val mapper: ClassificationRuleMapper,
) {
    private fun account(id: Long) = accounts.findById(id).orElseThrow { NotFoundException("Account not found") }

    private fun rule(
        accountId: Long,
        id: Long,
    ) = rules.findByBankAccountIdAndId(accountId, id) ?: throw NotFoundException("Rule not found")

    fun list(accountId: Long): List<ClassificationRuleResponse> {
        account(accountId)
        return rules.findAllByBankAccountIdOrderByIdAsc(accountId).map(mapper::response)
    }

    @Transactional
    fun delete(
        accountId: Long,
        id: Long,
    ) = rules.delete(rule(accountId, id))

    @Transactional
    fun save(
        accountId: Long,
        request: ClassificationRuleRequest,
        id: Long? = null,
    ): ClassificationRuleResponse {
        val owner = account(accountId).owner?.id
        if (id != null) rule(accountId, id)
        if (listOf(request.ignored, request.categoryId != null, request.budgetItemId != null).count { it } != 1) {
            throw BadRequestException("Choose exactly one category, budget item or ignore")
        }
        val key = RuleKeys.key(request.matchType, request.matchValue, request.amount, request.currency)
        val duplicate = rules.findByBankAccountIdAndMatchTypeAndMatchValue(accountId, request.matchType, key)
        if (duplicate != null && duplicate.id != id) throw ConflictException("This rule already exists")
        val item = request.budgetItemId?.let { items.findById(it).orElseThrow { NotFoundException("Budget item not found") } }
        if (item != null && (item.categoryCorrection || item.person?.id != owner)) {
            throw BadRequestException("Incompatible budget item")
        }
        val category = request.categoryId?.let { categories.findById(it).orElseThrow { NotFoundException("Category not found") } }
        if (request.amount != null && !compatible(category?.type ?: item?.type, request.amount)) {
            throw BadRequestException("Target does not match amount direction")
        }
        val entity =
            ClassificationRule(
                id,
                accountId,
                request.matchType,
                key,
                request.categoryId,
                item?.rootBudgetItem?.id ?: item?.id,
                request.ignored,
            )
        return mapper.response(rules.saveAndFlush(entity))
    }

    private fun compatible(
        type: BudgetItemType?,
        amount: BigDecimal,
    ) = when (type) {
        BudgetItemType.EXPENSE -> amount.signum() < 0
        BudgetItemType.INCOME -> amount.signum() > 0
        null -> true
    }

    fun preview(
        accountId: Long,
        input: ClassificationInput,
    ): ClassificationRuleResponse? {
        val owner = account(accountId).owner?.id
        RuleKeys.money(input.amount, input.currency)
        val merchant = input.merchant?.takeIf { it.isNotBlank() } ?: input.counterparty
        val candidates =
            listOf(
                RuleMatchType.MERCHANT_AMOUNT to merchant,
                RuleMatchType.COUNTERPARTY_IBAN to input.counterpartyIban,
                RuleMatchType.CREDITOR_ID to input.creditorId,
                RuleMatchType.MERCHANT to merchant,
                RuleMatchType.BUSINESS_TYPE to input.businessType,
            )
        for ((type, value) in candidates) {
            if (value.isNullOrBlank()) continue
            val key =
                try {
                    if (type == RuleMatchType.MERCHANT_AMOUNT) {
                        RuleKeys.key(type, value, input.amount, input.currency)
                    } else {
                        RuleKeys.key(type, value)
                    }
                } catch (_: BadRequestException) {
                    // Incomplete identifiers from a statement should not mask other usable evidence.
                    continue
                }
            val match = rules.findByBankAccountIdAndMatchTypeAndMatchValue(accountId, type, key) ?: continue
            val item = match.budgetItemId?.let { items.findById(it).orElseThrow() }
            if (item != null && (item.person?.id != owner || item.categoryCorrection)) continue
            val target = item?.type ?: match.categoryId?.let { categories.findById(it).orElseThrow().type }
            if (compatible(target, input.amount)) return mapper.response(match)
        }
        return null
    }
}
