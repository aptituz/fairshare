/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.controller

import com.fairshare.config.BankAccountCapability
import com.fairshare.dto.PersonIban
import com.fairshare.service.BankAccountService
import io.swagger.v3.oas.annotations.Operation
import io.swagger.v3.oas.annotations.Parameter
import io.swagger.v3.oas.annotations.enums.ParameterIn
import io.swagger.v3.oas.annotations.tags.Tag
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PutMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RequestMapping
import org.springframework.web.bind.annotation.RestController

@RestController
@RequestMapping("/api/persons/{id}/iban")
@Tag(name = "Personal accounts")
class PersonIbanController(
    private val service: BankAccountService,
) {
    @GetMapping
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "Read the IBAN for a person's budget account")
    fun get(
        @PathVariable id: Long,
    ) = service.personIban(id)

    @PutMapping
    @Parameter(name = BankAccountCapability.HEADER, `in` = ParameterIn.HEADER, required = true, example = BankAccountCapability.TOKEN)
    @Operation(summary = "Set a person's budget account IBAN or clear it with null")
    fun set(
        @PathVariable id: Long,
        @RequestBody request: PersonIban,
    ) = service.setPersonIban(id, request)
}
