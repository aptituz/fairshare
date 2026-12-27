/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.mapper

import com.fairshare.dto.BankAccountRequest
import com.fairshare.dto.BankAccountResponse
import com.fairshare.dto.CreateSavingsAccountRequest
import com.fairshare.dto.SavingsAccountResponse
import com.fairshare.dto.UpdateSavingsAccountRequest
import com.fairshare.model.BankAccount

fun BankAccount.toBankResponse() = BankAccountResponse(id, name, owner?.id, startDate, endDate, iban)

fun BankAccountResponse.toLegacy() = SavingsAccountResponse(id, name, ownerId, startDate, endDate)

fun CreateSavingsAccountRequest.toBankRequest() = BankAccountRequest(name, ownerId, startDate, endDate)

fun UpdateSavingsAccountRequest.toBankRequest() = BankAccountRequest(name, ownerId, startDate, endDate)
