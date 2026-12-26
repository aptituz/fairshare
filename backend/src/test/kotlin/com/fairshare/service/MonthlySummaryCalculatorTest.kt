/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.service

import com.fairshare.model.BudgetItem
import com.fairshare.model.BudgetItemType
import com.fairshare.model.Category
import com.fairshare.model.Frequency
import com.fairshare.model.Person
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.math.BigDecimal
import java.time.LocalDate
import java.time.YearMonth

class MonthlySummaryCalculatorTest {
    private val calculator = MonthlySummaryCalculator(CostSplitCalculator())

    @Test
    fun `case A uses personal cost share when usable income exceeds cost share`() {
        val personA = Person(id = 1, name = "Alex", username = "alex")
        val personB = Person(id = 2, name = "Bo", username = "bo")

        val incomeItems =
            listOf(
                budgetItem("Income A", "3000.00", BudgetItemType.INCOME, personA),
                budgetItem("Income B", "2000.00", BudgetItemType.INCOME, personB),
            )
        val expenseItems =
            listOf(
                budgetItem("Personal A", "500.00", BudgetItemType.EXPENSE, personA),
                budgetItem("Personal B", "500.00", BudgetItemType.EXPENSE, personB),
                budgetItem("Shared", "1000.00", BudgetItemType.EXPENSE, null),
            )

        val split = calculator.calculateCostSplit(incomeItems, expenseItems, YearMonth.of(2025, 3), listOf(personA, personB))
        val summary = calculator.calculateSummary(incomeItems, expenseItems, YearMonth.of(2025, 3))

        assertBigDecimalEquals("2000.00", split.budgetPerPerson)
        assertBigDecimalEquals("4000.00", split.sharedHouseholdBudgetBalanceWithoutOneTimeIncome)
        assertBigDecimalEquals("5000.00", split.totalHouseholdIncome)
        assertBigDecimalEquals("2000.00", split.totalHouseholdExpenditure)
        assertBigDecimalEquals("3000.00", summary.householdBudgetBalance)

        val aSplit = split.costSplit.first { it.personId == personA.id }
        val bSplit = split.costSplit.first { it.personId == personB.id }

        assertBigDecimalEquals("1000.00", aSplit.personalCostShare)
        assertBigDecimalEquals("0.00", bSplit.personalCostShare)
        assertBigDecimalEquals("1000.00", aSplit.personalContribution)
        assertBigDecimalEquals("0.00", bSplit.personalContribution)
    }

    @Test
    fun `case B contributes usable income when cost share exceeds usable income`() {
        val personA = Person(id = 1, name = "Alex", username = "alex")
        val personB = Person(id = 2, name = "Bo", username = "bo")

        val incomeItems =
            listOf(
                budgetItem("Income A", "2000.00", BudgetItemType.INCOME, personA),
                budgetItem("Income B", "1500.00", BudgetItemType.INCOME, personB),
            )
        val expenseItems =
            listOf(
                budgetItem("Personal A", "800.00", BudgetItemType.EXPENSE, personA),
                budgetItem("Personal B", "1000.00", BudgetItemType.EXPENSE, personB),
                budgetItem("Shared", "2900.00", BudgetItemType.EXPENSE, null),
            )

        val split = calculator.calculateCostSplit(incomeItems, expenseItems, YearMonth.of(2025, 3), listOf(personA, personB))
        val summary = calculator.calculateSummary(incomeItems, expenseItems, YearMonth.of(2025, 3))

        assertBigDecimalEquals("300.00", split.budgetPerPerson)
        assertBigDecimalEquals("600.00", split.sharedHouseholdBudgetBalanceWithoutOneTimeIncome)
        assertBigDecimalEquals("3500.00", split.totalHouseholdIncome)
        assertBigDecimalEquals("4700.00", split.totalHouseholdExpenditure)
        assertBigDecimalEquals("-1200.00", summary.householdBudgetBalance)

        val aSplit = split.costSplit.first { it.personId == personA.id }
        val bSplit = split.costSplit.first { it.personId == personB.id }

        assertBigDecimalEquals("1700.00", aSplit.personalCostShare)
        assertBigDecimalEquals("1200.00", bSplit.personalCostShare)
        assertBigDecimalEquals("1200.00", aSplit.personalContribution)
        assertBigDecimalEquals("500.00", bSplit.personalContribution)
    }

    @Test
    fun `calculateSummary groups income and expenses with shared first and category rank ordering`() {
        val personA = Person(id = 1, name = "Alex", username = "alex")
        val catRent = Category(id = 1, name = "Wohnen", type = BudgetItemType.EXPENSE, rank = 1)
        val catFixed = Category(id = 2, name = "Fixkosten", type = BudgetItemType.EXPENSE, rank = 2)

        val incomeItems =
            listOf(
                budgetItem("Gehalt", "3000.00", BudgetItemType.INCOME, personA),
                budgetItem("Kindergeld", "250.00", BudgetItemType.INCOME, null),
            )
        val expenseItems =
            listOf(
                BudgetItem(
                    id = 10,
                    name = "Versicherung",
                    amount = BigDecimal("600.00"),
                    type = BudgetItemType.EXPENSE,
                    frequency = Frequency.YEARLY,
                    planned = true,
                    categoryCorrection = false,
                    startDate = LocalDate.of(2025, 1, 1),
                    endDate = null,
                    dueDate = "2025-03",
                    category = catFixed,
                    person = null,
                ),
                BudgetItem(
                    id = 11,
                    name = "Miete",
                    amount = BigDecimal("1400.00"),
                    type = BudgetItemType.EXPENSE,
                    frequency = Frequency.MONTHLY,
                    planned = true,
                    categoryCorrection = false,
                    startDate = LocalDate.of(2025, 1, 1),
                    endDate = null,
                    category = catRent,
                    person = null,
                ),
            )

        val summary = calculator.calculateSummary(incomeItems, expenseItems, YearMonth.of(2025, 3))

        assertEquals(listOf("Gemeinsam", "Alex"), summary.incomeGroups.map { it.personName })
        assertBigDecimalEquals("250.00", summary.incomeGroups[0].total)
        assertBigDecimalEquals("3000.00", summary.incomeGroups[1].total)

        val sharedExpenses = summary.expenseGroups.single()
        assertEquals("Gemeinsam", sharedExpenses.personName)
        assertEquals(listOf("Wohnen", "Fixkosten"), sharedExpenses.categories.map { it.categoryName })
        val fixed = sharedExpenses.categories[1]
        assertTrue(fixed.hasOneTimeOrDue)
        assertBigDecimalEquals("600.00", fixed.oneTimeDelta)
        assertBigDecimalEquals("650.00", fixed.total)
        assertEquals(2, fixed.items.size)
        assertTrue(fixed.items.any { it.isDue && it.name == "Versicherung (faellig)" })
    }

    private fun budgetItem(
        name: String,
        amount: String,
        type: BudgetItemType,
        person: Person?,
    ): BudgetItem =
        BudgetItem(
            name = name,
            amount = BigDecimal(amount),
            type = type,
            frequency = Frequency.MONTHLY,
            planned = true,
            categoryCorrection = false,
            startDate = LocalDate.of(2025, 3, 1),
            endDate = null,
            category = null,
            person = person,
        )

    private fun assertBigDecimalEquals(
        expected: String,
        actual: BigDecimal,
    ) {
        assertEquals(0, BigDecimal(expected).compareTo(actual), "Expected $expected but was $actual")
    }
}
