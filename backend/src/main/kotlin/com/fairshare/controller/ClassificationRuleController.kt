/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.controller

import com.fairshare.config.BankAccountCapability
import com.fairshare.dto.ClassificationInput
import com.fairshare.dto.ClassificationRuleRequest
import com.fairshare.service.ClassificationRuleService
import io.swagger.v3.oas.annotations.Operation
import io.swagger.v3.oas.annotations.Parameter
import io.swagger.v3.oas.annotations.enums.ParameterIn
import io.swagger.v3.oas.annotations.tags.Tag
import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.DeleteMapping
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.PutMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.ResponseStatus
import org.springframework.web.bind.annotation.RestController

@RestController
@RequestMapping("/api/bank-accounts/{accountId}/classification-rules")
@Tag(name = "Transaction classification rules")
class ClassificationRuleController(
    private val service: ClassificationRuleService,
) {
    @GetMapping
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "List rules for one bank account")
    fun list(
        @PathVariable accountId: Long,
    ) = service.list(accountId)

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "Create an exact match rule targeting a category, budget item or ignore")
    fun create(
        @PathVariable accountId: Long,
        @RequestBody request: ClassificationRuleRequest,
    ) = service.save(accountId, request)

    @PutMapping("/{id}")
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "Replace a classification rule")
    fun replace(
        @PathVariable accountId: Long,
        @PathVariable id: Long,
        @RequestBody request: ClassificationRuleRequest,
    ) = service.save(accountId, request, id)

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "Remove a classification rule")
    fun delete(
        @PathVariable accountId: Long,
        @PathVariable id: Long,
    ) = service.delete(accountId, id)

    @PostMapping("/preview")
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(
        summary = "Preview the winning rule without storing a transaction",
        description = "Merchant + signed money, IBAN, creditor ID, merchant, then business type. No match returns 204.",
    )
    fun preview(
        @PathVariable accountId: Long,
        @RequestBody input: ClassificationInput,
    ) = service.preview(accountId, input)?.let { ResponseEntity.ok(it) } ?: ResponseEntity.noContent().build()
}
