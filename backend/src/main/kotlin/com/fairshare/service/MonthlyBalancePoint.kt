/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.service

import java.math.BigDecimal

data class MonthlyBalancePoint(
    val month: String,
    val totalBalance: BigDecimal,
    val expectedBalance: BigDecimal,
    val expectedMonthlySavings: BigDecimal,
)
