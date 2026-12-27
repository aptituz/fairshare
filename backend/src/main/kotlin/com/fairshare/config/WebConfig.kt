/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.config

import org.springframework.beans.factory.annotation.Value
import org.springframework.boot.web.servlet.FilterRegistrationBean
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.core.Ordered
import org.springframework.web.filter.ShallowEtagHeaderFilter
import org.springframework.web.servlet.config.annotation.CorsRegistry
import org.springframework.web.servlet.config.annotation.InterceptorRegistry
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer

@Configuration
class WebConfig(
    @Value("\${fairshare.cors.allowed-origins:http://localhost:5173}")
    private val allowedOriginsValue: String,
) : WebMvcConfigurer {
    override fun addInterceptors(registry: InterceptorRegistry) {
        registry.addInterceptor(BankAccountCapability).addPathPatterns("/api/bank-accounts", "/api/bank-accounts/**", "/api/persons/*/iban")
    }

    override fun addCorsMappings(registry: CorsRegistry) {
        val allowedOrigins =
            allowedOriginsValue
                .split(",")
                .map { it.trim() }
                .filter { it.isNotEmpty() }
        registry
            .addMapping("/**")
            .allowedOrigins(*allowedOrigins.toTypedArray())
            .allowedMethods("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS")
            .allowedHeaders("*")
            .exposedHeaders("X-Request-ID", "ETag")
            .allowCredentials(true)
    }

    @Bean
    fun shallowEtagHeaderFilter(): FilterRegistrationBean<ShallowEtagHeaderFilter> =
        FilterRegistrationBean(ShallowEtagHeaderFilter()).apply {
            addUrlPatterns(
                "/api/categories/*",
                "/api/categories",
                "/api/persons/*",
                "/api/persons",
                "/api/savings-accounts/*",
                "/api/savings-accounts",
                "/api/budget/*",
                "/api/budget-items/*",
                "/api/budget-items",
                "/api/wealth/*",
            )
            order = Ordered.LOWEST_PRECEDENCE - 10
            setName("shallowEtagHeaderFilter")
        }
}
