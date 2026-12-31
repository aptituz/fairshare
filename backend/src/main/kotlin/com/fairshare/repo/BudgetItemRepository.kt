/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.repo

import com.fairshare.model.BudgetItem
import com.fairshare.model.BudgetItemType
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.Modifying
import org.springframework.data.jpa.repository.Query
import org.springframework.data.repository.query.Param
import java.time.LocalDate

interface BudgetItemRepository : JpaRepository<BudgetItem, Long> {
    @Query(
        """
        select count(b) from BudgetItem b
        where lower(trim(b.name)) = lower(:name) and b.type = :type and b.categoryCorrection = false
          and (b.person.id = :owner or (b.person is null and :owner is null))
          and (b.category.id = :category or (b.category is null and :category is null))
          and (:root is null or coalesce(b.rootBudgetItem.id, b.id) <> :root)
          and (b.endDate is null or b.endDate >= :start) and (:endDate is null or b.startDate <= :endDate)
        """,
    )
    fun countDuplicates(
        name: String,
        type: BudgetItemType,
        owner: Long?,
        category: Long?,
        root: Long?,
        start: LocalDate,
        endDate: LocalDate?,
    ): Long

    @Query(value = "SELECT COUNT(*) FROM bank_transactions WHERE budget_item_id = :id", nativeQuery = true)
    fun transactionCount(id: Long): Long

    @Query(value = "SELECT COUNT(*) FROM transaction_classification_rules WHERE budget_item_id = :id", nativeQuery = true)
    fun ruleCount(id: Long): Long

    @Modifying
    @Query(value = "UPDATE bank_transactions SET budget_item_id = NULL WHERE budget_item_id = :id", nativeQuery = true)
    fun unassignTransactions(id: Long)

    @Modifying
    @Query(value = "DELETE FROM transaction_classification_rules WHERE budget_item_id = :id", nativeQuery = true)
    fun removeRules(id: Long)

    fun findByType(type: BudgetItemType): List<BudgetItem>

    fun findByPersonId(personId: Long): List<BudgetItem>

    fun findByPersonIsNull(): List<BudgetItem>

    fun findByTypeAndPersonId(
        type: BudgetItemType,
        personId: Long,
    ): List<BudgetItem>

    fun findByTypeAndPersonIsNull(type: BudgetItemType): List<BudgetItem>

    @Query(
        """
        select b
        from BudgetItem b
        where b.type = :type
          and b.startDate <= :monthEnd
          and (b.endDate is null or b.endDate >= :monthStart)
        """,
    )
    fun findForMonth(
        @Param("type") type: BudgetItemType,
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): List<BudgetItem>

    @Query(
        """
        select b
        from BudgetItem b
        where b.type = :type
          and b.startDate <= :monthEnd
          and (b.endDate is null or b.endDate >= :monthStart)
          and b.startDate = (
            select max(b2.startDate)
            from BudgetItem b2
            where b2.rootBudgetItem = b.rootBudgetItem
              and b2.type = :type
              and b2.startDate <= :monthEnd
              and (b2.endDate is null or b2.endDate >= :monthStart)
          )
          and b.id = (
            select max(b3.id)
            from BudgetItem b3
            where b3.rootBudgetItem = b.rootBudgetItem
              and b3.type = :type
              and b3.startDate = b.startDate
              and b3.startDate <= :monthEnd
              and (b3.endDate is null or b3.endDate >= :monthStart)
          )
        """,
    )
    fun findEffectiveForMonth(
        @Param("type") type: BudgetItemType,
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): List<BudgetItem>

    @Query(
        """
        select b
        from BudgetItem b
        where b.type = :type
          and b.startDate <= :monthEnd
          and (b.endDate is null or b.endDate >= :monthStart)
          and ((:personId is null and b.person is null) or b.person.id = :personId)
          and b.startDate = (
            select max(b2.startDate)
            from BudgetItem b2
            where b2.rootBudgetItem = b.rootBudgetItem
              and b2.type = :type
              and ((:personId is null and b2.person is null) or b2.person.id = :personId)
              and b2.startDate <= :monthEnd
              and (b2.endDate is null or b2.endDate >= :monthStart)
          )
          and b.id = (
            select max(b3.id)
            from BudgetItem b3
            where b3.rootBudgetItem = b.rootBudgetItem
              and b3.type = :type
              and ((:personId is null and b3.person is null) or b3.person.id = :personId)
              and b3.startDate = b.startDate
              and b3.startDate <= :monthEnd
              and (b3.endDate is null or b3.endDate >= :monthStart)
          )
        """,
    )
    fun findEffectiveForMonthByPerson(
        @Param("type") type: BudgetItemType,
        @Param("personId") personId: Long?,
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): List<BudgetItem>

    @Query(
        """
        select b
        from BudgetItem b
        where b.startDate <= :monthEnd
          and (b.endDate is null or b.endDate >= :monthStart)
          and ((:personId is null and b.person is null) or b.person.id = :personId)
          and b.startDate = (
            select max(b2.startDate)
            from BudgetItem b2
            where b2.rootBudgetItem = b.rootBudgetItem
              and ((:personId is null and b2.person is null) or b2.person.id = :personId)
              and b2.startDate <= :monthEnd
              and (b2.endDate is null or b2.endDate >= :monthStart)
          )
          and b.id = (
            select max(b3.id)
            from BudgetItem b3
            where b3.rootBudgetItem = b.rootBudgetItem
              and ((:personId is null and b3.person is null) or b3.person.id = :personId)
              and b3.startDate = b.startDate
              and b3.startDate <= :monthEnd
              and (b3.endDate is null or b3.endDate >= :monthStart)
          )
        """,
    )
    fun findEffectiveForMonthByPerson(
        @Param("personId") personId: Long?,
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): List<BudgetItem>

    @Query(
        """
        select b
        from BudgetItem b
        where b.startDate <= :monthEnd
          and (b.endDate is null or b.endDate >= :monthStart)
          and b.startDate = (
            select max(b2.startDate)
            from BudgetItem b2
            where b2.rootBudgetItem = b.rootBudgetItem
              and b2.startDate <= :monthEnd
              and (b2.endDate is null or b2.endDate >= :monthStart)
          )
          and b.id = (
            select max(b3.id)
            from BudgetItem b3
            where b3.rootBudgetItem = b.rootBudgetItem
              and b3.startDate = b.startDate
              and b3.startDate <= :monthEnd
              and (b3.endDate is null or b3.endDate >= :monthStart)
          )
        """,
    )
    fun findEffectiveForMonth(
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): List<BudgetItem>

    @Query(
        """
        select b
        from BudgetItem b
        where b.planned = true
          and b.type = :type
          and b.category.id = :categoryId
          and b.startDate <= :monthEnd
          and (b.endDate is null or b.endDate >= :monthStart)
          and ((:personId is null and b.person is null) or b.person.id = :personId)
        """,
    )
    fun findPlannedForCategoryAndMonth(
        @Param("type") type: BudgetItemType,
        @Param("categoryId") categoryId: Long,
        @Param("personId") personId: Long?,
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): List<BudgetItem>

    @Query(
        """
        select b
        from BudgetItem b
        where b.planned = false
          and b.categoryCorrection = true
          and b.type = :type
          and b.category.id = :categoryId
          and b.startDate <= :monthEnd
          and (b.endDate is null or b.endDate >= :monthStart)
          and ((:personId is null and b.person is null) or b.person.id = :personId)
        """,
    )
    fun findUnplannedForCategoryAndMonth(
        @Param("type") type: BudgetItemType,
        @Param("categoryId") categoryId: Long,
        @Param("personId") personId: Long?,
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): List<BudgetItem>

    fun existsByCategoryId(categoryId: Long): Boolean

    fun existsByPersonId(personId: Long): Boolean

    @Query(
        """
        select b
        from BudgetItem b
        where b.rootBudgetItem.id = :rootId
        order by b.startDate, b.id
        """,
    )
    fun findHistoryByRootId(
        @Param("rootId") rootId: Long,
    ): List<BudgetItem>

    @Query(
        """
        select b
        from BudgetItem b
        where b.rootBudgetItem.id = :rootId
          and b.startDate <= :monthEnd
          and (b.endDate is null or b.endDate >= :monthStart)
          and b.startDate = (
            select max(b2.startDate)
            from BudgetItem b2
            where b2.rootBudgetItem.id = :rootId
              and b2.startDate <= :monthEnd
              and (b2.endDate is null or b2.endDate >= :monthStart)
          )
          and b.id = (
            select max(b3.id)
            from BudgetItem b3
            where b3.rootBudgetItem.id = :rootId
              and b3.startDate = b.startDate
              and b3.startDate <= :monthEnd
              and (b3.endDate is null or b3.endDate >= :monthStart)
          )
        """,
    )
    fun findEffectiveByRootForMonth(
        @Param("rootId") rootId: Long,
        @Param("monthStart") monthStart: LocalDate,
        @Param("monthEnd") monthEnd: LocalDate,
    ): BudgetItem?
}
