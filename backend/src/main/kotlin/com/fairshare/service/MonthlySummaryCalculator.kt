/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.service

import com.fairshare.dto.CategoryKey
import com.fairshare.dto.ExpenseCategoryGroupResponse
import com.fairshare.dto.ExpenseItemSummary
import com.fairshare.dto.ExpensePersonGroupResponse
import com.fairshare.dto.IncomeItemSummary
import com.fairshare.dto.IncomePersonGroupResponse
import com.fairshare.dto.MonthlyCostSplitResponse
import com.fairshare.dto.MonthlySummaryResponse
import com.fairshare.dto.PersonKey
import com.fairshare.model.BudgetItem
import com.fairshare.model.Frequency
import com.fairshare.model.Person
import org.springframework.stereotype.Service
import java.math.BigDecimal
import java.time.YearMonth

@Service
class MonthlySummaryCalculator(
    private val costSplitCalculator: CostSplitCalculator,
) {
    fun calculateSummary(
        incomeItems: List<BudgetItem>,
        expenseItems: List<BudgetItem>,
        month: YearMonth,
    ): MonthlySummaryResponse {
        val dueExpenses = dueExpensesForMonth(expenseItems, month)
        val totalDueExpenses = dueExpenses.fold(BigDecimal.ZERO) { acc, item -> acc.add(item.amount) }
        val totalHouseholdIncome = sumMonthlyAmounts(incomeItems)
        val totalHouseholdExpenditure = sumMonthlyAmounts(expenseItems).add(totalDueExpenses)

        val incomeGroups = buildIncomeGroups(incomeItems)
        val expenseGroups = buildExpenseGroups(expenseItems, dueExpenses)

        return MonthlySummaryResponse(
            totalHouseholdIncome = totalHouseholdIncome,
            totalHouseholdExpenditure = totalHouseholdExpenditure,
            householdBudgetBalance = totalHouseholdIncome.subtract(totalHouseholdExpenditure),
            incomeGroups = incomeGroups,
            expenseGroups = expenseGroups,
        )
    }

    fun calculateCostSplit(
        incomeItems: List<BudgetItem>,
        expenseItems: List<BudgetItem>,
        month: YearMonth,
        persons: List<Person>,
    ): MonthlyCostSplitResponse {
        val dueExpenses = dueExpensesForMonth(expenseItems, month)
        val totalDueExpenses = dueExpenses.fold(BigDecimal.ZERO) { acc, item -> acc.add(item.amount) }
        val totalHouseholdIncome = sumMonthlyAmounts(incomeItems)
        val totalHouseholdIncomeRecurring =
            incomeItems
                .filter { !(it.frequency == Frequency.ONE_TIME && !it.planned) }
                .let { sumMonthlyAmounts(it) }
        val totalHouseholdExpenditure = sumMonthlyAmounts(expenseItems).add(totalDueExpenses)

        val sharedHouseholdIncomeTotal =
            incomeItems
                .filter { it.person == null }
                .let { sumMonthlyAmounts(it) }
        val sharedHouseholdExpenditureTotal =
            expenseItems
                .filter { it.person == null }
                .let { sumMonthlyAmounts(it) }
        val sharedHouseholdDueExpensesTotal =
            dueExpenses
                .filter { it.person == null }
                .fold(BigDecimal.ZERO) { acc, item -> acc.add(item.amount) }
        val personalHouseholdDueExpensesTotal =
            dueExpenses
                .filter { it.person != null }
                .fold(BigDecimal.ZERO) { acc, item -> acc.add(item.amount) }
        val reserveItems =
            expenseItems.filter { item ->
                when (item.frequency) {
                    Frequency.QUARTERLY,
                    Frequency.HALF_YEARLY,
                    Frequency.YEARLY,
                    -> true
                    else -> false
                }
            }
        val sharedHouseholdReserveShare =
            reserveItems
                .filter { it.person == null }
                .let { sumMonthlyAmounts(it) }
        val personalReserveTotals =
            reserveItems
                .filter { it.person?.id != null }
                .groupBy { it.person!!.id }
                .mapValues { (_, items) -> sumMonthlyAmounts(items) }

        val personalIncomeTotals =
            incomeItems
                .filter { it.person?.id != null }
                .groupBy { it.person!!.id }
                .mapValues { (_, items) -> sumMonthlyAmounts(items) }

        val personalExpenseTotals =
            expenseItems
                .filter { it.person?.id != null }
                .groupBy { it.person!!.id }
                .mapValues { (_, items) -> sumMonthlyAmounts(items) }

        val sharedHouseholdBudgetBalanceWithoutOneTimeIncome =
            totalHouseholdIncomeRecurring.subtract(sharedHouseholdExpenditureTotal)

        val costSplitResult =
            costSplitCalculator.calculate(
                persons = persons,
                personalIncomeTotals = personalIncomeTotals,
                personalExpenseTotals = personalExpenseTotals,
                personalReserveTotals = personalReserveTotals,
                sharedHouseholdIncomeTotal = sharedHouseholdIncomeTotal,
                sharedHouseholdExpenditureTotal = sharedHouseholdExpenditureTotal,
                sharedHouseholdBudgetBalanceWithoutOneTimeIncome = sharedHouseholdBudgetBalanceWithoutOneTimeIncome,
            )

        return MonthlyCostSplitResponse(
            totalHouseholdIncome = totalHouseholdIncome,
            totalHouseholdIncomeRecurring = totalHouseholdIncomeRecurring,
            totalHouseholdExpenditure = totalHouseholdExpenditure,
            sharedHouseholdExpenditureTotal = costSplitResult.sharedHouseholdExpenditureTotal,
            sharedHouseholdDueExpensesTotal = sharedHouseholdDueExpensesTotal,
            personalHouseholdDueExpensesTotal = personalHouseholdDueExpensesTotal,
            sharedHouseholdReserveShare = sharedHouseholdReserveShare,
            sharedHouseholdBudgetBalanceWithoutOneTimeIncome = sharedHouseholdBudgetBalanceWithoutOneTimeIncome,
            budgetPerPerson = costSplitResult.budgetPerPerson,
            costSplit = costSplitResult.costSplit,
        )
    }

    private fun buildIncomeGroups(incomeItems: List<BudgetItem>): List<IncomePersonGroupResponse> {
        val grouped =
            incomeItems
                .groupBy { personKey(it) }
                .map { (key, items) ->
                    val sortedItems =
                        items
                            .map {
                                IncomeItemSummary(
                                    budgetItemId = it.id,
                                    name = it.name,
                                    monthlyAmount = it.monthlyAmount(),
                                    frequency = it.frequency,
                                )
                            }.sortedBy { it.name.lowercase() }
                    IncomePersonGroupResponse(
                        personId = key.id,
                        personName = key.name,
                        total = sumMonthlyAmounts(items),
                        items = sortedItems,
                    )
                }
        return orderSharedFirst(grouped) { it.personName }
    }

    private fun buildExpenseGroups(
        expenseItems: List<BudgetItem>,
        dueExpenses: List<BudgetItem>,
    ): List<ExpensePersonGroupResponse> {
        val entries =
            expenseItems.map { item ->
                Triple(
                    personKey(item),
                    categoryKey(item),
                    Pair(
                        item.category?.rank ?: Int.MAX_VALUE,
                        ExpenseItemSummary(
                            budgetItemId = item.id,
                            name = item.name,
                            monthlyAmount = item.monthlyAmount(),
                            frequency = item.frequency,
                            isDue = false,
                        ),
                    ),
                )
            } +
                dueExpenses.map { item ->
                    Triple(
                        personKey(item),
                        categoryKey(item),
                        Pair(
                            item.category?.rank ?: Int.MAX_VALUE,
                            ExpenseItemSummary(
                                budgetItemId = item.id,
                                name = "${item.name} (faellig)",
                                monthlyAmount = item.amount,
                                frequency = item.frequency,
                                isDue = true,
                            ),
                        ),
                    )
                }

        val groups =
            entries
                .groupBy { it.first }
                .map { (person, personEntries) ->
                    val categories =
                        personEntries
                            .groupBy { it.second }
                            .map { (category, categoryEntries) ->
                                val rank = categoryEntries.minOf { it.third.first }
                                val items =
                                    categoryEntries
                                        .map { it.third.second }
                                        .sortedBy { it.name.lowercase() }
                                val total = items.fold(BigDecimal.ZERO) { acc, item -> acc.add(item.monthlyAmount) }
                                val specialItems = items.filter { it.frequency == Frequency.ONE_TIME || it.isDue }
                                val hasOneTimeOrDue = specialItems.isNotEmpty()
                                val oneTimeDelta =
                                    specialItems.fold(BigDecimal.ZERO) { acc, item -> acc.add(item.monthlyAmount) }
                                ExpenseCategoryGroupResponse(
                                    categoryId = category.id,
                                    categoryName = category.name,
                                    rank = rank,
                                    total = total,
                                    hasOneTimeOrDue = hasOneTimeOrDue,
                                    oneTimeDelta = oneTimeDelta,
                                    items = items,
                                )
                            }.sortedWith(
                                compareBy<ExpenseCategoryGroupResponse> { it.rank }
                                    .thenBy { it.categoryName.lowercase() },
                            )
                    val total = categories.fold(BigDecimal.ZERO) { acc, category -> acc.add(category.total) }
                    ExpensePersonGroupResponse(
                        personId = person.id,
                        personName = person.name,
                        total = total,
                        categories = categories,
                    )
                }

        return orderSharedFirst(groups) { it.personName }
    }
}

private const val SHARED_GROUP_NAME = "Gemeinsam"

private fun <T> orderSharedFirst(
    items: List<T>,
    nameSelector: (T) -> String,
): List<T> =
    items.sortedWith(
        compareBy<T> { if (nameSelector(it) == SHARED_GROUP_NAME) 0 else 1 }
            .thenBy { nameSelector(it).lowercase() },
    )

private fun dueExpensesForMonth(
    items: List<BudgetItem>,
    month: YearMonth,
): List<BudgetItem> =
    items.filter { item ->
        val dueDate = item.dueDate ?: return@filter false
        val intervalMonths =
            when (item.frequency) {
                Frequency.QUARTERLY -> 3
                Frequency.HALF_YEARLY -> 6
                Frequency.YEARLY -> 12
                else -> return@filter false
            }
        val dueMonth = YearMonth.parse(dueDate)
        val monthsBetween =
            (month.year - dueMonth.year) * 12 + (month.monthValue - dueMonth.monthValue)
        monthsBetween >= 0 && monthsBetween % intervalMonths == 0
    }

private fun categoryKey(item: BudgetItem): CategoryKey =
    CategoryKey(
        id = item.category?.id,
        name = item.category?.name ?: "Uncategorized",
    )

private fun personKey(item: BudgetItem): PersonKey =
    PersonKey(
        id = item.person?.id,
        name = item.person?.name ?: SHARED_GROUP_NAME,
    )

private fun sumMonthlyAmounts(items: Iterable<BudgetItem>): BigDecimal =
    items.fold(BigDecimal.ZERO) { acc, budgetItem -> acc.add(budgetItem.monthlyAmount()) }
