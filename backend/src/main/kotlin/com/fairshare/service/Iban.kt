/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.service

import com.fairshare.exception.BadRequestException

internal object Iban {
    fun normalize(input: String?): String? {
        val value = input?.filterNot(Char::isWhitespace)?.takeIf { it.isNotEmpty() } ?: return null
        if (!value.matches(Regex("[A-Za-z]{2}[0-9]{2}[A-Za-z0-9]{11,30}"))) throw BadRequestException("Invalid IBAN")
        val iban = value.uppercase()
        if (iban.startsWith("DE") && !iban.matches(Regex("DE[0-9]{20}"))) throw BadRequestException("Invalid IBAN")
        val remainder =
            (iban.drop(4) + iban.take(4)).fold(0) { acc, char ->
                val number = char.digitToInt(36)
                (acc * (if (number < 10) 10 else 100) + number) % 97
            }
        if (remainder != 1 || iban.substring(2, 4).toInt() !in 2..98) throw BadRequestException("Invalid IBAN")
        return iban
    }
}
