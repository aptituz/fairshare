/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.repo

import com.fairshare.model.BankAccount
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Query
import org.springframework.data.repository.query.Param
import java.time.LocalDate

interface BankAccountRepository : JpaRepository<BankAccount, Long> {
    fun findByIban(iban: String): BankAccount?

    @Query(value = "SELECT COUNT(*) FROM bank_transactions", nativeQuery = true)
    fun countBankTransactions(): Long

    @Query(
        """
        select a.id
        from BankAccount a
        where (a.startDate is null or a.startDate <= :monthEnd)
          and (a.endDate is null or a.endDate >= :monthStart)
        """,
    )
    fun findActiveIdsForMonth(
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): List<Long>
}
