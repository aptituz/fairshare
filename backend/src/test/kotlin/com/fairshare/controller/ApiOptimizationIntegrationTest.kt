/*
 * Copyright (C) 2026 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

package com.fairshare.controller

import com.fairshare.model.BudgetItem
import com.fairshare.model.BudgetItemType
import com.fairshare.model.Category
import com.fairshare.model.Person
import com.fairshare.repo.BudgetItemRepository
import com.fairshare.repo.CategoryRepository
import com.fairshare.repo.PersonRepository
import com.fairshare.service.JwtService
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.get
import java.math.BigDecimal
import java.time.LocalDate

@SpringBootTest(
    properties = [
        "spring.datasource.url=jdbc:h2:mem:api-opt-test;DB_CLOSE_DELAY=-1",
        "spring.datasource.username=sa",
        "spring.datasource.password=",
        "spring.jpa.hibernate.ddl-auto=create-drop",
        "spring.jpa.open-in-view=false",
        "spring.liquibase.enabled=false",
    ],
)
@AutoConfigureMockMvc
class ApiOptimizationIntegrationTest(
    @Autowired private val mockMvc: MockMvc,
    @Autowired private val jwtService: JwtService,
    @Autowired private val personRepository: PersonRepository,
    @Autowired private val categoryRepository: CategoryRepository,
    @Autowired private val budgetItemRepository: BudgetItemRepository,
) {
    @Test
    fun `etag returns 304 on matching If-None-Match and omits null fields in JSON`() {
        val person = personRepository.save(Person(name = "Alex", username = "etag-user"))
        val category = categoryRepository.save(Category(name = "Wohnen", type = BudgetItemType.EXPENSE, rank = 1))
        val sharedItem =
            budgetItemRepository.save(
                BudgetItem(
                    name = "Miete",
                    amount = BigDecimal("1200.00"),
                    type = BudgetItemType.EXPENSE,
                    startDate = LocalDate.of(2026, 1, 1),
                    category = category,
                    person = null,
                ),
            )
        sharedItem.rootBudgetItem = sharedItem
        budgetItemRepository.save(sharedItem)
        val token = jwtService.generateToken(person.username, person.tokenVersion)

        try {
            val firstResult =
                mockMvc
                    .get("/api/budget-items") {
                        header("Authorization", "Bearer $token")
                        param("type", "EXPENSE")
                        param("month", "2026-10")
                        param("shared", "true")
                    }.andExpect {
                        status { isOk() }
                        header { string("Cache-Control", "private, no-cache") }
                        header { exists("ETag") }
                        jsonPath("$[0].categoryId") { value(category.id) }
                        jsonPath("$[0].category") { doesNotExist() }
                        jsonPath("$[0].person") { doesNotExist() }
                        jsonPath("$[0].endDate") { doesNotExist() }
                        jsonPath("$[0].dueDate") { doesNotExist() }
                    }.andReturn()

            val etag = firstResult.response.getHeader("ETag")
            assertNotNull(etag)
            assertFalse(firstResult.response.contentAsString.contains("\"endDate\""))

            val notModified =
                mockMvc
                    .get("/api/budget-items") {
                        header("Authorization", "Bearer $token")
                        header("If-None-Match", etag!!)
                        param("type", "EXPENSE")
                        param("month", "2026-10")
                        param("shared", "true")
                    }.andExpect {
                        status { isNotModified() }
                    }.andReturn()

            assertEquals("", notModified.response.contentAsString)

            mockMvc
                .get("/api/auth/status")
                .andExpect {
                    status { isOk() }
                    header { string("Cache-Control", "no-store") }
                    header { doesNotExist("ETag") }
                }

            mockMvc
                .get("/api/budget/monthly-summary") {
                    header("Authorization", "Bearer $token")
                    param("month", "2026-10")
                }.andExpect {
                    status { isOk() }
                    jsonPath("$.incomeGroups") { isArray() }
                    jsonPath("$.expenseGroups[0].personName") { value("Gemeinsam") }
                    jsonPath("$.expenseGroups[0].categories[0].categoryName") { value("Wohnen") }
                    jsonPath("$.costSplit") { doesNotExist() }
                    jsonPath("$.expensesByCategory") { doesNotExist() }
                }

            mockMvc
                .get("/api/budget/cost-split") {
                    header("Authorization", "Bearer $token")
                    param("month", "2026-10")
                }.andExpect {
                    status { isOk() }
                    jsonPath("$.costSplit[0].personId") { value(person.id) }
                    jsonPath("$.expenseGroups") { doesNotExist() }
                }
        } finally {
            budgetItemRepository.deleteById(sharedItem.id!!)
            categoryRepository.deleteById(category.id!!)
            personRepository.deleteById(person.id!!)
        }
    }
}
