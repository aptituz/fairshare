/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.service

import com.fairshare.dto.CreateSavingsAccountRequest
import com.fairshare.dto.UpdateSavingsAccountRequest
import com.fairshare.mapper.toBankRequest
import com.fairshare.mapper.toLegacy
import org.springframework.stereotype.Service

@Service
class SavingsAccountService(
    private val accounts: BankAccountService,
) {
    fun list() = accounts.list().map { it.toLegacy() }

    fun create(request: CreateSavingsAccountRequest) = accounts.create(request.toBankRequest()).toLegacy()

    fun update(
        id: Long,
        request: UpdateSavingsAccountRequest,
    ) = accounts.updateLegacy(id, request.toBankRequest()).toLegacy()

    fun delete(id: Long) = accounts.delete(id)
}
