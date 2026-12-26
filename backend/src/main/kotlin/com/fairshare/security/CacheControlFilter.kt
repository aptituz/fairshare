/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.security

import jakarta.servlet.FilterChain
import jakarta.servlet.http.HttpServletRequest
import jakarta.servlet.http.HttpServletResponse
import org.springframework.core.Ordered
import org.springframework.core.annotation.Order
import org.springframework.http.HttpHeaders
import org.springframework.stereotype.Component
import org.springframework.web.filter.OncePerRequestFilter

@Component
@Order(Ordered.LOWEST_PRECEDENCE - 20)
class CacheControlFilter : OncePerRequestFilter() {
    override fun doFilterInternal(
        request: HttpServletRequest,
        response: HttpServletResponse,
        filterChain: FilterChain,
    ) {
        val path = request.servletPath.ifEmpty { request.requestURI }
        val isEtagEligibleGet =
            request.method.equals("GET", ignoreCase = true) &&
                etagPrefixes.any { prefix -> path == prefix || path.startsWith("$prefix/") }

        if (isEtagEligibleGet) {
            response.setHeader(HttpHeaders.CACHE_CONTROL, "private, no-cache")
        } else {
            response.setHeader(HttpHeaders.CACHE_CONTROL, "no-store")
        }
        filterChain.doFilter(request, response)
    }

    private companion object {
        val etagPrefixes =
            listOf(
                "/api/categories",
                "/api/persons",
                "/api/savings-accounts",
                "/api/budget",
                "/api/budget-items",
                "/api/wealth",
            )
    }
}
