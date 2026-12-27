/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.dto

import java.math.BigDecimal

data class ClassificationInput(
    val amount: BigDecimal,
    val currency: String = "EUR",
    val merchant: String? = null,
    val counterparty: String? = null,
    val counterpartyIban: String? = null,
    val creditorId: String? = null,
    val businessType: String? = null,
)
