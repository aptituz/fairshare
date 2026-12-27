/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.service

import com.fairshare.exception.BadRequestException
import com.fairshare.model.RuleMatchType
import java.math.BigDecimal
import java.math.RoundingMode

internal object RuleKeys {
    fun key(
        type: RuleMatchType,
        value: String,
        amount: BigDecimal? = null,
        currency: String? = null,
    ): String {
        if (value.isBlank()) throw BadRequestException("Missing match value")
        if (type != RuleMatchType.MERCHANT_AMOUNT && (amount != null || currency != null)) {
            throw BadRequestException("Only merchant amount rules accept money")
        }
        val text = value.trim().replace(Regex("\\s+"), " ").lowercase()
        val key =
            when (type) {
                RuleMatchType.MERCHANT_AMOUNT -> money(amount, currency ?: "EUR") + ":" + text
                RuleMatchType.COUNTERPARTY_IBAN -> Iban.normalize(value) ?: throw BadRequestException("Missing IBAN")
                RuleMatchType.CREDITOR_ID -> {
                    val id = value.filterNot(Char::isWhitespace).uppercase()
                    if (!id.matches(Regex("[A-Z]{2}[0-9]{2}[A-Z0-9]{4,31}"))) throw BadRequestException("Invalid creditor ID")
                    id
                }
                else -> text
            }
        if (key.length > 255) throw BadRequestException("Match value too long")
        return key
    }

    fun money(
        amount: BigDecimal?,
        currency: String,
    ): String {
        if (!currency.matches(Regex("[A-Za-z]{3}"))) throw BadRequestException("Invalid currency")
        if (amount == null ||
            amount.scale() !in -17..100 ||
            amount.precision() - amount.scale() > 17 ||
            amount.stripTrailingZeros().scale() > 2
        ) {
            throw BadRequestException("Expected a signed amount with at most two decimal places")
        }
        return currency.uppercase() + ":" + amount.setScale(2, RoundingMode.UNNECESSARY).toPlainString()
    }
}
