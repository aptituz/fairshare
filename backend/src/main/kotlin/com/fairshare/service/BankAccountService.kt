/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.service

import com.fairshare.dto.BankAccountRequest
import com.fairshare.dto.BankAccountResponse
import com.fairshare.dto.PersonIban
import com.fairshare.exception.BadRequestException
import com.fairshare.exception.ConflictException
import com.fairshare.exception.NotFoundException
import com.fairshare.mapper.toBankResponse
import com.fairshare.model.BankAccount
import com.fairshare.repo.BankAccountRepository
import com.fairshare.repo.PersonRepository
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Isolation
import org.springframework.transaction.annotation.Transactional

@Service
@Transactional
class BankAccountService(
    private val accounts: BankAccountRepository,
    private val persons: PersonRepository,
) {
    @Transactional(readOnly = true)
    fun list(): List<BankAccountResponse> = accounts.findAll().map { it.toBankResponse() }

    private fun person(id: Long) = persons.findById(id).orElseThrow { NotFoundException("Person not found") }

    @Transactional(readOnly = true)
    fun personIban(id: Long) = PersonIban(person(id).iban)

    // Cross-table IBAN checks must also hold when personal and bank accounts change concurrently.
    @Transactional(isolation = Isolation.SERIALIZABLE)
    fun setPersonIban(
        id: Long,
        request: PersonIban,
    ): PersonIban {
        val person = person(id)
        val iban = Iban.normalize(request.iban)
        if (iban != null && iban != person.iban && (accounts.findByIban(iban) != null || persons.existsByIban(iban))) {
            throw ConflictException("This IBAN is already in use")
        }
        person.iban = iban
        return PersonIban(persons.saveAndFlush(person).iban)
    }

    @Transactional(isolation = Isolation.SERIALIZABLE)
    fun create(request: BankAccountRequest) = save(BankAccount(name = ""), request)

    @Transactional(isolation = Isolation.SERIALIZABLE)
    fun update(
        id: Long,
        request: BankAccountRequest,
    ) = save(find(id), request)

    fun updateLegacy(
        id: Long,
        request: BankAccountRequest,
    ): BankAccountResponse {
        val account = find(id)
        return save(account, request.copy(iban = account.iban))
    }

    private fun find(id: Long) = accounts.findById(id).orElseThrow { NotFoundException("Bank account $id not found") }

    private fun save(
        account: BankAccount,
        request: BankAccountRequest,
    ): BankAccountResponse {
        val name = request.name.trim()
        if (name.isBlank()) throw BadRequestException("Account name cannot be blank")
        if (request.endDate != null && request.endDate.isBefore(request.startDate)) {
            throw BadRequestException("End date must be after start date")
        }
        val iban = Iban.normalize(request.iban)
        if (iban != null && iban != account.iban && (accounts.findByIban(iban) != null || persons.existsByIban(iban))) {
            throw ConflictException("This IBAN is already in use")
        }
        val owner = request.ownerId?.let { persons.findById(it).orElseThrow { NotFoundException("Person $it not found") } }
        account.name = name
        account.owner = owner
        account.startDate = request.startDate
        account.endDate = request.endDate
        account.iban = iban
        return try {
            accounts.saveAndFlush(account).toBankResponse()
        } catch (_: DataIntegrityViolationException) {
            throw ConflictException("Account could not be saved. Check whether the IBAN is already in use.")
        }
    }

    fun delete(id: Long) {
        val account = find(id)
        try {
            accounts.delete(account)
            accounts.flush()
        } catch (_: DataIntegrityViolationException) {
            throw ConflictException("This account still has transactions or classification rules")
        }
    }
}
