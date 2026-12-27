/*
 * Copyright (C) 2026 Fairshare contributors
 * SPDX-License-Identifier: GPL-3.0-only
 */
package com.fairshare.controller

import com.fairshare.repo.PersonRepository
import com.fairshare.service.JwtService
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
                header(capability, "other, $token ")
            }.andExpect {
                status { isOk() }
                header { string(capability, token) }
                header { exists("Link") }
                header { string("Access-Control-Expose-Headers", "$capability, Link") }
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
        mvc.get("/api/data/export") { header("Authorization", auth) }.andExpect {
            status { isOk() }
            jsonPath("$.savingsAccounts[0].iban") { doesNotExist() }
        }
        mvc
            .get("/api/data/export") {
                header("Authorization", auth)
                header(capability, token)
            }.andExpect {
                status { isOk() }
                jsonPath("$.savingsAccounts[0].iban") { value("DE09000000000000000001") }
            }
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
}
