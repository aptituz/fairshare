/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.model

import jakarta.persistence.Entity
import jakarta.persistence.EnumType
import jakarta.persistence.Enumerated
import jakarta.persistence.GeneratedValue
import jakarta.persistence.GenerationType
import jakarta.persistence.Id
import jakarta.persistence.Table

@Entity
@Table(name = "transaction_classification_rules")
class ClassificationRule(
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    val id: Long? = null,
    val bankAccountId: Long,
    @Enumerated(EnumType.STRING)
    val matchType: RuleMatchType,
    val matchValue: String,
    val categoryId: Long?,
    val budgetItemId: Long?,
    val ignored: Boolean,
)
