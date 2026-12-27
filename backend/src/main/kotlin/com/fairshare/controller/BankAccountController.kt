/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.controller

import com.fairshare.config.BankAccountCapability
import com.fairshare.dto.BankAccountRequest
import com.fairshare.dto.BankAccountResponse
import com.fairshare.service.BankAccountService
import io.swagger.v3.oas.annotations.Operation
import io.swagger.v3.oas.annotations.Parameter
import io.swagger.v3.oas.annotations.enums.ParameterIn
import io.swagger.v3.oas.annotations.tags.Tag
import org.springframework.http.HttpStatus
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
@RequestMapping("/api/bank-accounts")
@Tag(
    name = "Bank Accounts",
    description = "Requires Fairshare-Capabilities: bank-accounts.v1. PUT replaces all fields, including the optional IBAN.",
)
class BankAccountController(
    private val bankAccountService: BankAccountService,
) {
    @GetMapping
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "List bank accounts")
    fun list(): List<BankAccountResponse> = bankAccountService.list()

    @PostMapping
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "Create a bank account")
    fun create(
        @RequestBody request: BankAccountRequest,
    ): BankAccountResponse = bankAccountService.create(request)

    @PutMapping("/{id}")
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "Update a bank account")
    fun update(
        @PathVariable id: Long,
        @RequestBody request: BankAccountRequest,
    ): BankAccountResponse = bankAccountService.update(id, request)

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "Delete a bank account")
    fun delete(
        @PathVariable id: Long,
    ) {
        bankAccountService.delete(id)
    }
}
