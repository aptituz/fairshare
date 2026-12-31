/*
 * Copyright (C) 2026 Fairshare contributors
 * SPDX-License-Identifier: GPL-3.0-only
 */
package com.fairshare.controller

import com.fairshare.repo.PersonRepository
import com.fairshare.service.JwtService
import jakarta.persistence.EntityManager
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.http.MediaType
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.delete
import org.springframework.test.web.servlet.get
import org.springframework.test.web.servlet.post
import org.springframework.test.web.servlet.put
import org.springframework.transaction.annotation.Transactional

@SpringBootTest(
    properties = [
        "spring.datasource.url=jdbc:h2:mem:bank-api;MODE=PostgreSQL;DB_CLOSE_DELAY=-1",
        "spring.datasource.username=sa",
        "spring.datasource.password=",
        "spring.jpa.hibernate.ddl-auto=none",
    ],
)
@AutoConfigureMockMvc
@Transactional
class BankAccountIntegrationTest(
    @Autowired private val entityManager: EntityManager,
    @Autowired private val mvc: MockMvc,
    @Autowired private val jwt: JwtService,
    @Autowired private val persons: PersonRepository,
    @Autowired private val db: JdbcTemplate,
) {
    private val auth: String get() = persons.findAll().first().let { "Bearer " + jwt.generateToken(it.username, it.tokenVersion) }
    private val capability = "Fairshare-Capabilities"
    private val token = "bank-accounts.v1"
    private val endpoint = "/api/bank-accounts"
    private val legacy = "/api/savings-accounts"
    private val body = """{"name":"Test","startDate":"2026-01-01"}"""
    private val withIban = """{"name":"Test","startDate":"2026-01-01","iban":"de09 0000 0000 0000 0000 01"}"""

    @Test
    fun `capability discovery is opt-in and protects writes before binding`() {
        mvc.get("/api/auth/me") { header("Authorization", auth) }.andExpect {
            status { isOk() }
            header { doesNotExist(capability) }
        }
        mvc
            .get("/api/auth/me") {
                header("Authorization", auth)
                header("Origin", "http://localhost:5173")
                header(capability, "other, $token ")
            }.andExpect {
                status { isOk() }
                header { string(capability, token) }
                header { exists("Link") }
                header { string("Access-Control-Expose-Headers", "X-Request-ID, ETag, $capability, Link") }
            }
        mvc.get(endpoint) { header("Authorization", auth) }.andExpect { status { isNotFound() } }
        mvc
            .post(endpoint) {
                header("Authorization", auth)
                header(capability, "bank-accounts.v10")
                contentType = MediaType.APPLICATION_JSON
                content = "{"
            }.andExpect { status { isNotFound() } }
    }

    @Test
    fun `old client can edit new account without seeing or losing iban`() {
        mvc
            .post(endpoint) {
                header("Authorization", auth)
                header(capability, token)
                contentType = MediaType.APPLICATION_JSON
                content = withIban
            }.andExpect {
                status { isOk() }
                jsonPath("$.iban") { value("DE09000000000000000001") }
                header { string("Cache-Control", "no-store") }
            }
        val legacyExport =
            mvc
                .get("/api/data/export") { header("Authorization", auth) }
                .andExpect {
                    status { isOk() }
                    jsonPath("$.savingsAccounts[0].iban") { doesNotExist() }
                }.andReturn()
        assertEquals(true, legacyExport.response.getHeaders("Vary").contains(capability))
        val optedInExport =
            mvc
                .get("/api/data/export") {
                    header("Authorization", auth)
                    header(capability, token)
                }.andExpect {
                    status { isOk() }
                    jsonPath("$.savingsAccounts[0].iban") { value("DE09000000000000000001") }
                }.andReturn()
        assertEquals(true, optedInExport.response.getHeaders("Vary").contains(capability))
        val id = db.queryForObject("SELECT id FROM bank_accounts", Long::class.java)
        mvc.get(legacy) { header("Authorization", auth) }.andExpect {
            status { isOk() }
            jsonPath("$[0].iban") { doesNotExist() }
        }
        mvc
            .put("$legacy/$id") {
                header("Authorization", auth)
                contentType = MediaType.APPLICATION_JSON
                content = body.replace("Test", "Updated")
            }.andExpect {
                status { isOk() }
                jsonPath("$.iban") { doesNotExist() }
            }
        mvc
            .get(endpoint) {
                header("Authorization", auth)
                header(capability, token)
            }.andExpect {
                status { isOk() }
                jsonPath("$[0].iban") { value("DE09000000000000000001") }
                jsonPath("$[0].name") { value("Updated") }
            }
        mvc
            .put("$endpoint/$id") {
                header("Authorization", auth)
                header(capability, token)
                contentType = MediaType.APPLICATION_JSON
                content = body
            }.andExpect {
                status { isOk() }
                jsonPath("$.iban") { doesNotExist() }
            }
        mvc
            .delete("$endpoint/$id") {
                header("Authorization", auth)
                header(capability, token)
            }.andExpect { status { isNoContent() } }
    }

    @Test
    fun `migrated tables enforce account boundaries and unique rules`() {
        db.update("INSERT INTO bank_accounts (name,start_date) VALUES ('One',DATE '2025-01-01'), ('Two',DATE '2025-01-01')")
        val ids = db.queryForList("SELECT id FROM bank_accounts", Long::class.java)
        val rule = """INSERT INTO transaction_classification_rules (bank_account_id,match_type,match_value,ignored)
            VALUES (?, 'MERCHANT','Test',true)"""
        for (id in ids) db.update(rule, id)
        assertEquals(2, db.queryForObject("SELECT COUNT(*) FROM transaction_classification_rules", Int::class.java))
        assertThrows(DataIntegrityViolationException::class.java) { db.update(rule, ids.first()) }
        val insert = """INSERT INTO bank_transactions (bank_account_id,booking_date,amount,currency)
            VALUES (?, DATE '2026-01-01',-10.50,'EUR')"""
        db.update(insert, ids.first())
        assertThrows(DataIntegrityViolationException::class.java) { db.update(insert, -1) }
        assertThrows(DataIntegrityViolationException::class.java) { db.update("DELETE FROM bank_accounts WHERE id=?", ids.first()) }
    }

    @Test
    fun `reject invalid checksums and duplicate normalized identifiers`() {
        fun createAccount(json: String) =
            mvc.post(endpoint) {
                header("Authorization", auth)
                header(capability, token)
                contentType = MediaType.APPLICATION_JSON
                content = json
            }
        createAccount(withIban.replace("de09", "de10")).andExpect { status { isBadRequest() } }
        createAccount(withIban).andExpect { status { isOk() } }
        createAccount(withIban.replace("de09 ", "DE09")).andExpect { status { isConflict() } }
    }

    @Test
    fun `legacy creation supports multiple accounts without IBAN`() {
        repeat(2) {
            mvc
                .post(legacy) {
                    header("Authorization", auth)
                    contentType = MediaType.APPLICATION_JSON
                    content = body
                }.andExpect { status { isOk() } }
        }
        assertEquals(2, db.queryForObject("SELECT COUNT(*) FROM bank_accounts WHERE iban IS NULL", Int::class.java))
    }

    @Test
    fun `persons hold IBANs via bank accounts and not separately on persons`() {
        val person = persons.findAll().first()
        val personalAccount =
            """{"name":"Girokonto","ownerId":${person.id},"startDate":"2026-01-01","iban":"de09 0000 0000 0000 0000 01"}"""
        mvc
            .post(endpoint) {
                header("Authorization", auth)
                header(capability, token)
                contentType = MediaType.APPLICATION_JSON
                content = personalAccount
            }.andExpect {
                status { isOk() }
                jsonPath("$.ownerId") { value(person.id!!.toInt()) }
                jsonPath("$.iban") { value("DE09000000000000000001") }
            }
        mvc.get("/api/persons") { header("Authorization", auth) }.andExpect { jsonPath("$[*].iban") { isEmpty() } }
        mvc
            .get("/api/persons/${person.id}/iban") {
                header("Authorization", auth)
                header(capability, token)
            }.andExpect { status { isNotFound() } }
        mvc
            .post(endpoint) {
                header("Authorization", auth)
                header(capability, token)
                contentType = MediaType.APPLICATION_JSON
                content = withIban
            }.andExpect { status { isConflict() } }
    }

    @Test
    fun `rules are scoped and preview respects priority currency direction and normalization`() {
        db.update("INSERT INTO bank_accounts (name,start_date) VALUES ('One',DATE '2025-01-01'), ('Two',DATE '2025-01-01')")
        val ids = db.queryForList("SELECT id FROM bank_accounts ORDER BY id", Long::class.java)
        val path = endpoint + "/" + ids.first() + "/classification-rules"
        val other = endpoint + "/" + ids.last() + "/classification-rules"

        fun post(
            url: String,
            payload: String,
        ) = mvc.post(url) {
            header("Authorization", auth)
            header(capability, token)
            contentType = MediaType.APPLICATION_JSON
            content = payload
        }
        mvc.get(path) { header("Authorization", auth) }.andExpect { status { isNotFound() } }
        val merchant = """{"matchType":"MERCHANT","matchValue":"Test Shop","ignored":true}"""
        val exact = """{"matchType":"MERCHANT_AMOUNT","matchValue":"Test Shop","amount":-4.50,"ignored":true}"""
        post(path, merchant).andExpect { status { isCreated() } }
        post(path, merchant.replace("Test Shop", "test shop"))
            .andExpect { status { isConflict() } }
        post(path, exact).andExpect { status { isCreated() } }
        post(path, exact.replace("-4.50", "-4.501")).andExpect { status { isBadRequest() } }
        post(path, merchant.replace("true", "false")).andExpect { status { isBadRequest() } }
        post(path, """{"matchType":"COUNTERPARTY_IBAN","matchValue":"de09 0000 0000 0000 0000 01","ignored":true}""")
            .andExpect { status { isCreated() } }
        val input = """{"amount":-4.5,"merchant":" TEST   shop ","counterpartyIban":"DE09000000000000000001"}"""
        post(other + "/preview", input).andExpect { status { isNoContent() } }
        post(path + "/preview", input).andExpect {
            jsonPath("$.matchType") { value("MERCHANT_AMOUNT") }
            jsonPath("$.currency") { value("EUR") }
            jsonPath("$.amount") { value(-4.5) }
        }
        post(path + "/preview", input.replace("-4.5", "4.5")).andExpect { jsonPath("$.matchType") { value("COUNTERPARTY_IBAN") } }
        post(path + "/preview", """{"amount":-4.5,"currency":"USD","counterparty":"test shop"}""")
            .andExpect { jsonPath("$.matchType") { value("MERCHANT") } }
        assertEquals(0, db.queryForObject("SELECT count(*) FROM bank_transactions", Int::class.java))
        val id = db.queryForObject("SELECT id FROM transaction_classification_rules WHERE match_type='MERCHANT'", Long::class.java)
        mvc
            .delete(other + "/" + id) {
                header("Authorization", auth)
                header(capability, token)
            }.andExpect { status { isNotFound() } }
        mvc
            .put(path + "/" + id) {
                header("Authorization", auth)
                header(capability, token)
                contentType = MediaType.APPLICATION_JSON
                content = merchant.replace("Test Shop", "Updated")
            }.andExpect { jsonPath("$.matchValue") { value("updated") } }
        mvc
            .delete(path + "/" + id) {
                header("Authorization", auth)
                header(capability, token)
            }.andExpect { status { isNoContent() } }
        mvc
            .get(path) {
                header("Authorization", auth)
                header(capability, token)
            }.andExpect { jsonPath("$.length()") { value(2) } }
    }

    @Test
    fun `direction filters rule targets and opted in backups remap account and category IDs`() {
        db.update("INSERT INTO bank_accounts (name,start_date) VALUES ('Test',DATE '2025-01-01')")
        val account = db.queryForObject("SELECT id FROM bank_accounts", Long::class.java)
        val expense = db.queryForObject("SELECT min(id) FROM categories WHERE type='EXPENSE'", Long::class.java)
        val path = "$endpoint/$account/classification-rules"

        fun post(
            url: String,
            payload: String,
        ) = mvc.post(url) {
            header("Authorization", auth)
            header(capability, token)
            contentType = MediaType.APPLICATION_JSON
            content = payload
        }
        post(path, """{"matchType":"CREDITOR_ID","matchValue":"DE00ZZZ00000000001","categoryId":$expense}""")
            .andExpect { status { isCreated() } }
        post(path, """{"matchType":"BUSINESS_TYPE","matchValue":"Example","ignored":true}""")
            .andExpect { status { isCreated() } }
        val input = """{"amount":-9,"creditorId":"de00 zzz00000000001","businessType":"example"}"""
        post("$path/preview", input).andExpect { jsonPath("$.categoryId") { value(expense!!.toInt()) } }
        post("$path/preview", input.replace("-9", "9")).andExpect { jsonPath("$.matchType") { value("BUSINESS_TYPE") } }
        mvc.get("/api/data/export") { header("Authorization", auth) }.andExpect { jsonPath("$.classificationRules") { doesNotExist() } }
        val backup =
            mvc
                .get("/api/data/export") {
                    header("Authorization", auth)
                    header(capability, token)
                }.andExpect { jsonPath("$.classificationRules.length()") { value(2) } }
                .andReturn()
                .response.contentAsString
        post("/api/data/import", backup).andExpect { status { isNoContent() } }
        val restored = db.queryForObject("SELECT id FROM bank_accounts", Long::class.java)
        val restoredCategory = db.queryForObject("SELECT min(id) FROM categories WHERE type='EXPENSE'", Long::class.java)
        post("$endpoint/$restored/classification-rules/preview", input)
            .andExpect { jsonPath("$.categoryId") { value(restoredCategory!!.toInt()) } }

        db.update(
            "INSERT INTO bank_transactions (bank_account_id,booking_date,amount,currency) VALUES (?, DATE '2026-01-01', -10.00, 'EUR')",
            restored,
        )
        post("/api/data/import", backup).andExpect { status { isConflict() } }
    }

    @Test
    fun `budget item rules respect ownership, owner changes and signed amount`() {
        db.update("INSERT INTO bank_accounts (name,start_date) VALUES ('Test',DATE '2025-01-01')")
        val account = db.queryForObject("SELECT id FROM bank_accounts", Long::class.java)
        val personId = persons.findAll().first().id
        val path = "$endpoint/$account/classification-rules"
        db.update(
            """INSERT INTO budget_items (name,amount,type,frequency,planned,category_correction,start_date,person_id)
                VALUES ('Shared',10,'EXPENSE','MONTHLY',true,false,DATE '2025-01-01',null),
                       ('Private',10,'EXPENSE','MONTHLY',true,false,DATE '2025-01-01',?)""",
            personId,
        )

        fun create(
            name: String,
            amount: Int,
        ) = mvc.post(path) {
            val item = db.queryForObject("SELECT id FROM budget_items WHERE name=?", Long::class.java, name)
            header("Authorization", auth)
            header(capability, token)
            contentType = MediaType.APPLICATION_JSON
            content = """{"matchType":"MERCHANT_AMOUNT","matchValue":"Example","amount":$amount,"budgetItemId":$item}"""
        }
        create("Private", -10).andExpect { status { isBadRequest() } }
        create("Shared", 10).andExpect { status { isBadRequest() } }
        create("Shared", -10).andExpect { status { isCreated() } }
        mvc
            .put("$endpoint/$account") {
                header("Authorization", auth)
                header(capability, token)
                contentType = MediaType.APPLICATION_JSON
                content = """{"name":"Test","ownerId":$personId,"startDate":"2025-01-01"}"""
            }.andExpect { status { isConflict() } }
    }

    @Test
    fun `same active budget name is rejected despite different amount and casing`() {
        fun create(
            name: String,
            amount: Int,
        ) = mvc.post("/api/budget-items") {
            header("Authorization", auth)
            contentType = MediaType.APPLICATION_JSON
            content = """{"name":"$name","type":"EXPENSE","amount":$amount,"startDate":"2026-01-01","categoryId":null}"""
        }
        create("Example", 10).andExpect { status { isOk() } }
        create("  EXAMPLE  ", 20).andExpect { status { isConflict() } }
    }

    @Test
    fun `linked budget deletion requires confirmation and retains the transaction`() {
        db.update("INSERT INTO bank_accounts (name,start_date) VALUES ('Test',DATE '2025-01-01')")
        val account = db.queryForObject("SELECT id FROM bank_accounts", Long::class.java)
        db.update(
            """INSERT INTO budget_items (name,amount,type,frequency,planned,category_correction,start_date)
                VALUES ('Example',10,'EXPENSE','MONTHLY',true,false,DATE '2026-01-01')""",
        )
        val id = db.queryForObject("SELECT id FROM budget_items WHERE name='Example'", Long::class.java)
        db.update("UPDATE budget_items SET root_budget_item_id = id WHERE id=?", id)
        db.update(
            """INSERT INTO bank_transactions (bank_account_id,booking_date,amount,currency,budget_item_id)
                VALUES (?,DATE '2026-01-01',-10,'EUR',?)""",
            account,
            id,
        )
        db.update(
            """INSERT INTO transaction_classification_rules (bank_account_id,match_type,match_value,budget_item_id)
                VALUES (?,'MERCHANT','Example',?)""",
            account,
            id,
        )
        val path = "/api/budget-items/$id"
        mvc.delete(path) { header("Authorization", auth) }.andExpect {
            status { isConflict() }
            jsonPath("$.code") { value("BUDGET_ITEM_ASSIGNED") }
        }
        assertEquals(1, db.queryForObject("SELECT COUNT(*) FROM bank_transactions WHERE budget_item_id=?", Int::class.java, id))
        assertEquals(1, db.queryForObject("SELECT COUNT(*) FROM transaction_classification_rules", Int::class.java))
        mvc.delete("$path?unassign=true") { header("Authorization", auth) }.andExpect { status { isNoContent() } }
        entityManager.flush()
        assertEquals(0, db.queryForObject("SELECT COUNT(*) FROM budget_items WHERE id=?", Int::class.java, id))
        assertEquals(1, db.queryForObject("SELECT COUNT(*) FROM bank_transactions WHERE budget_item_id IS NULL", Int::class.java))
        assertEquals(0, db.queryForObject("SELECT COUNT(*) FROM transaction_classification_rules", Int::class.java))
    }
}
