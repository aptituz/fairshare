/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.config

import com.fairshare.exception.NotFoundException
import jakarta.servlet.http.HttpServletRequest
import jakarta.servlet.http.HttpServletResponse
import org.springframework.web.servlet.HandlerInterceptor

object BankAccountCapability : HandlerInterceptor {
    const val HEADER = "Fairshare-Capabilities"
    const val TOKEN = "bank-accounts.v1"

    fun offered(request: HttpServletRequest): Boolean =
        request.getHeaders(HEADER).asSequence().any { line -> line.split(',').any { it.trim() == TOKEN } }

    override fun preHandle(
        request: HttpServletRequest,
        response: HttpServletResponse,
        handler: Any,
    ): Boolean {
        response.addHeader("Vary", HEADER)
        if (request.method != "OPTIONS" && !offered(request)) throw NotFoundException("Endpoint unavailable")
        return true
    }
}
