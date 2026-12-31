/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

import { computed, ref } from "vue";
import {
  bankAccountsEndpoint,
  bankAccountsHeaders,
  bankAccountsSupported,
  requestJson as request
} from "./authHttp";

const flattenCategories = (items) =>
  items
    .slice()
    .sort((a, b) => (a.rank ?? 0) - (b.rank ?? 0))
    .map((item) => ({
      ...item,
      depth: 0,
      label: item.name
    }));

const STORAGE_KEY = "fairshare.selectedMonth";

const currentMonth = () => {
  const date = new Date();
  const month = String(date.getMonth() + 1).padStart(2, "0");
  return `${date.getFullYear()}-${month}`;
};

export const useBudgetData = () => {
  const categories = ref([]);
  const persons = ref([]);
  const bankAccounts = ref([]);
  const budgetItems = ref([]);
  const summary = ref(null);
  const costSplit = ref(null);
  const error = ref("");
  const categorySaving = ref(false);
  const personSaving = ref(false);
  const budgetItemSaving = ref(false);
  const activeBudgetItemFilter = ref(null);
  const initialMonth = typeof window !== "undefined"
    ? window.localStorage.getItem(STORAGE_KEY) || currentMonth()
    : currentMonth();
  const summaryMonth = ref(initialMonth);

  const categoryOptions = computed(() => flattenCategories(categories.value));
  const incomeCategoryOptions = computed(() =>
    flattenCategories(categories.value.filter((category) => category.type === "INCOME"))
  );
  const expenseCategoryOptions = computed(() =>
    flattenCategories(categories.value.filter((category) => category.type === "EXPENSE"))
  );

  const invalidateMonthlyCaches = () => {
    summary.value = null;
    costSplit.value = null;
  };

  const fetchCategories = async () => {
    categories.value = await request("/api/categories");
  };

  const fetchPersons = async () => {
    persons.value = await request("/api/persons");
  };

  const fetchBankAccounts = async () => {
    bankAccounts.value = await request(bankAccountsEndpoint(), {
      headers: bankAccountsHeaders()
    });
  };

  const fetchMasterData = async () => {
    error.value = "";
    try {
      await Promise.all([
        fetchCategories(),
        fetchPersons(),
        fetchBankAccounts()
      ]);
    } catch (err) {
      error.value = err?.message || "Stammdaten konnten nicht geladen werden.";
    }
  };

  const fetchWealthBalances = async (year) => {
    if (!year) {
      return [];
    }
    try {
      return await request(`/api/wealth/balances/monthly?year=${year}`);
    } catch (err) {
      error.value = err?.message || "Kontostaende konnten nicht geladen werden.";
      return [];
    }
  };

  const fetchYearlySummary = async (year) => {
    if (!year) {
      return null;
    }
    try {
      return await request(`/api/budget/yearly-summary?year=${year}`);
    } catch (err) {
      error.value = err?.message || "Jahresuebersicht konnte nicht geladen werden.";
      return null;
    }
  };

  const fetchExpenseYearlySummary = async (year, personId) => {
    if (!year) {
      return null;
    }
    const personQuery = personId != null ? `&personId=${personId}` : "";
    try {
      return await request(`/api/budget/expenses/yearly?year=${year}${personQuery}`);
    } catch (err) {
      error.value = err?.message || "Ausgabenverlauf konnte nicht geladen werden.";
      return null;
    }
  };

  const fetchBudgetItemDueDates = async (id, year) => {
    if (!id || !year) {
      return null;
    }
    try {
      return await request(`/api/budget-items/${id}/due-dates?year=${year}`);
    } catch (err) {
      error.value = err?.message || "Faelligkeiten konnten nicht geladen werden.";
      return null;
    }
  };

  const deleteBankAccountBalance = async (id) => {
    error.value = "";
    try {
      await request(`/api/wealth/balances/${id}`, { method: "DELETE" });
      return true;
    } catch (err) {
      error.value = err?.message || "Kontostand konnte nicht geloescht werden.";
      return false;
    }
  };

  const exportData = async () => {
    error.value = "";
    try {
      return await request("/api/data/export", {
        headers: bankAccountsHeaders()
      });
    } catch (err) {
      error.value = err?.message || "Export fehlgeschlagen.";
      return null;
    }
  };

  const importData = async (payload) => {
    error.value = "";
    try {
      await request("/api/data/import", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload)
      });
      invalidateMonthlyCaches();
      budgetItems.value = [];
      await fetchMasterData();
      return true;
    } catch (err) {
      error.value = err?.message || "Import fehlgeschlagen.";
      return false;
    }
  };

  const fetchBudgetItems = async (filters = activeBudgetItemFilter.value) => {
    activeBudgetItemFilter.value = filters ? { ...filters } : null;
    const params = new URLSearchParams();
    if (summaryMonth.value) {
      params.set("month", summaryMonth.value);
    }
    if (filters?.type) {
      params.set("type", filters.type);
    }
    if (filters?.shared) {
      params.set("shared", "true");
    } else if (filters?.personId != null) {
      params.set("personId", String(filters.personId));
    }
    const query = params.toString() ? `?${params.toString()}` : "";
    error.value = "";
    try {
      budgetItems.value = await request(`/api/budget-items${query}`);
    } catch (err) {
      error.value = err?.message || "Budget-Posten konnten nicht geladen werden.";
    }
  };

  const fetchSummary = async () => {
    error.value = "";
    try {
      const query = summaryMonth.value ? `?month=${summaryMonth.value}` : "";
      summary.value = await request(`/api/budget/monthly-summary${query}`);
    } catch (err) {
      error.value = err?.message || "Monatsuebersicht konnte nicht geladen werden.";
    }
  };

  const fetchCostSplit = async () => {
    error.value = "";
    try {
      const query = summaryMonth.value ? `?month=${summaryMonth.value}` : "";
      costSplit.value = await request(`/api/budget/cost-split${query}`);
    } catch (err) {
      error.value = err?.message || "Kostenverteilung konnte nicht geladen werden.";
    }
  };

  const fetchMonthlySummaryForMonth = async (month) => {
    error.value = "";
    try {
      const query = month ? `?month=${month}` : "";
      return await request(`/api/budget/monthly-summary${query}`);
    } catch (err) {
      error.value = err?.message || "Monatsdaten konnten nicht geladen werden.";
      return null;
    }
  };

  const refreshViewData = async (view) => {
    invalidateMonthlyCaches();
    if (view === "overview") {
      await fetchSummary();
    } else if (view === "kostenverteilung") {
      await fetchCostSplit();
    }
  };

  const refreshAfterBudgetItemChange = async () => {
    invalidateMonthlyCaches();
    if (activeBudgetItemFilter.value) {
      await fetchBudgetItems(activeBudgetItemFilter.value);
    }
  };

  const setSummaryMonth = (value) => {
    summaryMonth.value = value;
    if (typeof window !== "undefined") {
      window.localStorage.setItem(STORAGE_KEY, value);
    }
  };

  const createCategory = async (type, name) => {
    const trimmedName = name.trim();
    if (!trimmedName) {
      return null;
    }
    categorySaving.value = true;
    error.value = "";
    try {
      const created = await request("/api/categories", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name: trimmedName, type })
      });
      if (created) {
        categories.value = [...categories.value, created];
      } else {
        await fetchCategories();
      }
      invalidateMonthlyCaches();
      return created || null;
    } catch (err) {
      error.value = err?.message || "Kategorie konnte nicht gespeichert werden.";
      return null;
    } finally {
      categorySaving.value = false;
    }
  };

  const updateCategory = async (id, name) => {
    if (!name.trim()) {
      error.value = "Bitte einen gueltigen Kategorienamen angeben.";
      return false;
    }
    error.value = "";
    try {
      const updated = await request(`/api/categories/${id}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name: name.trim() })
      });
      if (updated) {
        categories.value = categories.value.map((category) =>
          category.id === id ? updated : category
        );
      } else {
        await fetchCategories();
      }
      invalidateMonthlyCaches();
      return true;
    } catch (err) {
      error.value = err?.message || "Kategorie konnte nicht aktualisiert werden.";
      return false;
    }
  };

  const deleteCategory = async (id) => {
    error.value = "";
    try {
      await request(`/api/categories/${id}`, { method: "DELETE" });
      categories.value = categories.value.filter((category) => category.id !== id);
      invalidateMonthlyCaches();
    } catch (err) {
      error.value = err?.message || "Kategorie konnte nicht geloescht werden.";
    }
  };

  const createPerson = async (name) => {
    if (!name.trim()) {
      return false;
    }
    personSaving.value = true;
    error.value = "";
    try {
      const created = await request("/api/persons", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name: name.trim() })
      });
      if (created) {
        persons.value = [...persons.value, created];
      } else {
        await fetchPersons();
      }
      invalidateMonthlyCaches();
      return true;
    } catch (err) {
      error.value = err?.message || "Person konnte nicht gespeichert werden.";
      return false;
    } finally {
      personSaving.value = false;
    }
  };

  const updatePerson = async (id, name, username) => {
    if (!name.trim()) {
      error.value = "Bitte einen gueltigen Personennamen angeben.";
      return false;
    }
    if (!String(username || "").trim()) {
      error.value = "Bitte einen gueltigen Benutzernamen angeben.";
      return false;
    }
    error.value = "";
    try {
      const updated = await request(`/api/persons/${id}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name: name.trim(), username: String(username).trim() })
      });
      if (updated) {
        persons.value = persons.value.map((person) =>
          person.id === id ? updated : person
        );
      } else {
        await fetchPersons();
      }
      invalidateMonthlyCaches();
      return true;
    } catch (err) {
      error.value = err?.message || "Person konnte nicht aktualisiert werden.";
      return false;
    }
  };

  const setPersonPassword = async (id, newPassword) => {
    const trimmedPassword = String(newPassword || "").trim();
    if (!trimmedPassword) {
      error.value = "Bitte ein gueltiges Passwort angeben.";
      return false;
    }
    personSaving.value = true;
    error.value = "";
    try {
      await request(`/api/persons/${id}/password`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ newPassword: trimmedPassword })
      });
      persons.value = persons.value.map((person) =>
        person.id === id ? { ...person, hasPassword: true } : person
      );
      return true;
    } catch (err) {
      error.value = err?.message || "Passwort konnte nicht gesetzt werden.";
      return false;
    } finally {
      personSaving.value = false;
    }
  };

  const createBankAccount = async (name, ownerId, startDate, endDate, iban = null) => {
    if (!name.trim()) {
      error.value = "Bitte einen gueltigen Namen angeben.";
      return false;
    }
    if (!startDate) {
      error.value = "Bitte ein Startdatum angeben.";
      return false;
    }
    error.value = "";
    try {
      const payload = {
        name: name.trim(),
        ownerId,
        startDate,
        endDate: endDate || null,
        ...(bankAccountsSupported.value ? { iban: iban?.trim() || null } : {})
      };
      const created = await request(bankAccountsEndpoint(), {
        method: "POST",
        headers: { "Content-Type": "application/json", ...bankAccountsHeaders() },
        body: JSON.stringify(payload)
      });
      if (created) {
        bankAccounts.value = [...bankAccounts.value, created];
      } else {
        await fetchBankAccounts();
      }
      return true;
    } catch (err) {
      error.value = err?.message || "Bankkonto konnte nicht gespeichert werden.";
      return false;
    }
  };

  const updateBankAccount = async (id, name, ownerId, startDate, endDate, iban = null) => {
    if (!name.trim()) {
      error.value = "Bitte einen gueltigen Namen angeben.";
      return false;
    }
    if (!startDate) {
      error.value = "Bitte ein Startdatum angeben.";
      return false;
    }
    error.value = "";
    try {
      const payload = {
        name: name.trim(),
        ownerId,
        startDate,
        endDate: endDate || null,
        ...(bankAccountsSupported.value ? { iban: iban?.trim() || null } : {})
      };
      const updated = await request(`${bankAccountsEndpoint()}/${id}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json", ...bankAccountsHeaders() },
        body: JSON.stringify(payload)
      });
      if (updated) {
        bankAccounts.value = bankAccounts.value.map((account) =>
          account.id === id ? updated : account
        );
      } else {
        await fetchBankAccounts();
      }
      return true;
    } catch (err) {
      error.value = err?.message || "Bankkonto konnte nicht aktualisiert werden.";
      return false;
    }
  };

  const deleteBankAccount = async (id) => {
    error.value = "";
    try {
      await request(`${bankAccountsEndpoint()}/${id}`, {
        method: "DELETE",
        headers: bankAccountsHeaders()
      });
      bankAccounts.value = bankAccounts.value.filter((account) => account.id !== id);
    } catch (err) {
      error.value = err?.message || "Bankkonto konnte nicht geloescht werden.";
    }
  };

  const createBankAccountBalance = async (accountId, balanceDate, balanceAmount) => {
    const numericAmount = Number(balanceAmount);
    if (!accountId) {
      error.value = "Bitte ein Bankkonto waehlen.";
      return false;
    }
    if (!balanceDate) {
      error.value = "Bitte ein Datum waehlen.";
      return false;
    }
    if (Number.isNaN(numericAmount)) {
      error.value = "Bitte einen gueltigen Betrag angeben.";
      return false;
    }
    error.value = "";
    try {
      await request(`/api/wealth/accounts/${accountId}/balances`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          balanceDate,
          balanceAmount: numericAmount
        })
      });
      return true;
    } catch (err) {
      error.value = err?.message || "Kontostand konnte nicht gespeichert werden.";
      return false;
    }
  };

  const createBankAccountBalancesBulk = async (balanceDate, balances) => {
    if (!balanceDate) {
      error.value = "Bitte ein Datum waehlen.";
      return false;
    }
    if (!Array.isArray(balances) || balances.length === 0) {
      error.value = "Bitte mindestens ein Bankkonto auswaehlen.";
      return false;
    }
    const payload = balances
      .filter((entry) => entry.bankAccountId || entry.savingsAccountId)
      .map((entry) => ({
        savingsAccountId: entry.bankAccountId || entry.savingsAccountId,
        balanceAmount: Number(entry.balanceAmount || 0)
      }));
    if (payload.length === 0) {
      error.value = "Bitte mindestens ein Bankkonto auswaehlen.";
      return false;
    }
    error.value = "";
    try {
      await request("/api/wealth/balances/bulk", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          balanceDate,
          balances: payload
        })
      });
      return true;
    } catch (err) {
      error.value = err?.message || "Kontostaende konnten nicht gespeichert werden.";
      return false;
    }
  };

  const categoryNameFromId = (categoryId) => {
    if (!categoryId) {
      return "";
    }
    const match = categories.value.find((category) => category.id === categoryId);
    return match?.name || "";
  };

  const resolveCategoryId = async (categoryId, type) => {
    if (categoryId === null || categoryId === "") {
      return null;
    }
    if (typeof categoryId === "object") {
      if (categoryId.id) {
        return categoryId.id;
      }
      const label = categoryId.name || categoryId.label || "";
      if (!label) {
        return null;
      }
      categoryId = label;
    }
    if (typeof categoryId === "number") {
      return categoryId;
    }
    const rawValue = String(categoryId).trim();
    if (!rawValue) {
      return null;
    }
    const existing = categories.value.find(
      (category) => category.type === type && category.name.toLowerCase() === rawValue.toLowerCase()
    );
    if (existing) {
      return existing.id;
    }
    const created = await request("/api/categories", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ name: rawValue, type })
    });
    if (created) {
      categories.value = [...categories.value, created];
    } else {
      await fetchCategories();
    }
    return created?.id ?? null;
  };

  const createBudgetItem = async ({
    name,
    amount,
    categoryId,
    personId,
    type,
    frequency,
    startDate,
    endDate,
    planned,
    dueDate
  }) => {
    const numericAmount = Number(amount);
    if (Number.isNaN(numericAmount)) {
      error.value = "Bitte Betrag angeben.";
      return false;
    }
    const normalizedCategoryId = await resolveCategoryId(categoryId, type);
    if (normalizedCategoryId === undefined) {
      return false;
    }
    const normalizedPersonId = personId === null || personId === "" ? null : Number(personId);
    if (normalizedPersonId !== null && Number.isNaN(Number(normalizedPersonId))) {
      error.value = "Bitte eine gueltige Person waehlen.";
      return false;
    }
    const itemName = name?.trim() || categoryNameFromId(normalizedCategoryId) || "Einnahme";
    budgetItemSaving.value = true;
    error.value = "";
    try {
      await request("/api/budget-items", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          name: itemName,
          amount: numericAmount,
          type,
          categoryId: normalizedCategoryId,
          personId: normalizedPersonId,
          frequency: frequency || null,
          startDate: startDate || null,
          endDate: endDate || null,
          planned: planned ?? true,
          dueDate: dueDate || null
        })
      });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Transaktion konnte nicht gespeichert werden.";
      return false;
    } finally {
      budgetItemSaving.value = false;
    }
  };

  const updateBudgetItem = async (
    id,
    name,
    amount,
    categoryId,
    personId,
    type,
    frequency,
    startDate,
    endDate,
    planned,
    dueDate
  ) => {
    const trimmedName = name.trim();
    const numericAmount = Number(amount);
    if (Number.isNaN(numericAmount)) {
      error.value = "Bitte einen gueltigen Betrag angeben.";
      return false;
    }
    const resolvedType =
      type || budgetItems.value.find((item) => item.id === id)?.type;
    if (!resolvedType) {
      error.value = "Bitte eine gueltige Kategorie waehlen.";
      return false;
    }
    const normalizedCategoryId = await resolveCategoryId(categoryId, resolvedType);
    if (normalizedCategoryId === undefined) {
      return false;
    }
    const normalizedPersonId = personId === null || personId === "" ? null : Number(personId);
    if (normalizedPersonId !== null && Number.isNaN(Number(normalizedPersonId))) {
      error.value = "Bitte eine gueltige Person waehlen.";
      return false;
    }
    const resolvedName = trimmedName || categoryNameFromId(normalizedCategoryId) || "Einnahme";
    error.value = "";
    try {
      await request(`/api/budget-items/${id}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          name: resolvedName,
          amount: numericAmount,
          categoryId: normalizedCategoryId,
          personId: normalizedPersonId,
          frequency: frequency || null,
          startDate: startDate || null,
          endDate: endDate || null,
          planned: planned ?? null,
          dueDate: dueDate || null
        })
      });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Transaktion konnte nicht aktualisiert werden.";
      return false;
    }
  };

  const overrideBudgetItemForMonth = async (id, month, amount) => {
    const numericAmount = Number(amount);
    if (Number.isNaN(numericAmount)) {
      error.value = "Bitte einen gueltigen Betrag angeben.";
      return false;
    }
    if (!month) {
      error.value = "Bitte einen gueltigen Monat waehlen.";
      return false;
    }
    error.value = "";
    try {
      await request(`/api/budget-items/${id}/month-override`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ month, amount: numericAmount })
      });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Monatswert konnte nicht aktualisiert werden.";
      return false;
    }
  };

  const changeBudgetItemValue = async (id, amount, startMonth, endMonth) => {
    const numericAmount = Number(amount);
    if (Number.isNaN(numericAmount)) {
      error.value = "Bitte einen gueltigen Betrag angeben.";
      return false;
    }
    if (!startMonth) {
      error.value = "Bitte einen gueltigen Startmonat waehlen.";
      return false;
    }
    error.value = "";
    try {
      await request(`/api/budget-items/${id}/value-change`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          amount: numericAmount,
          startMonth,
          endMonth: endMonth || null
        })
      });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Wert konnte nicht angepasst werden.";
      return false;
    }
  };

  const suspendBudgetItem = async (id, startMonth, endMonth) => {
    if (!startMonth) {
      error.value = "Bitte einen gueltigen Startmonat waehlen.";
      return false;
    }
    error.value = "";
    try {
      await request(`/api/budget-items/${id}/suspend`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          startMonth,
          endMonth: endMonth || null
        })
      });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Budget-Posten konnte nicht ausgesetzt werden.";
      return false;
    }
  };

  const resumeBudgetItem = async (id, startMonth) => {
    if (!startMonth) {
      error.value = "Bitte einen gueltigen Startmonat waehlen.";
      return false;
    }
    error.value = "";
    try {
      await request(`/api/budget-items/${id}/resume`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ startMonth })
      });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Budget-Posten konnte nicht fortgesetzt werden.";
      return false;
    }
  };

  const fetchBudgetItemHistory = async (id) => {
    if (!id) {
      error.value = "Bitte einen gueltigen Budget-Posten waehlen.";
      return [];
    }
    error.value = "";
    try {
      return await request(`/api/budget-items/${id}/history`);
    } catch (err) {
      error.value = err?.message || "Historie konnte nicht geladen werden.";
      return [];
    }
  };

  const deleteBudgetItemSuspension = async (id) => {
    if (!id) {
      return false;
    }
    error.value = "";
    try {
      await request(`/api/budget-items/suspensions/${id}`, { method: "DELETE" });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Aussetzung konnte nicht geloescht werden.";
      return false;
    }
  };

  const moveBudgetItem = async (id, personId) => {
    error.value = "";
    try {
      const query = personId == null ? "" : `?personId=${personId}`;
      await request(`/api/budget-items/${id}/budget${query}`, { method: "PUT" });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Budget konnte nicht geändert werden.";
      return false;
    }
  };

  const deleteBudgetItem = async (id) => {
    error.value = "";
    try {
      const path = `/api/budget-items/${id}`;
      try {
        await request(path, { method: "DELETE" });
      } catch (err) {
        if (err?.code !== "BUDGET_ITEM_ASSIGNED") throw err;
        if (!window.confirm("Diesem Budgetposten sind Umsätze oder Regeln zugeordnet. Zuordnungen aufheben und die Regeln und den Posten löschen? Die Umsätze bleiben erhalten.")) return;
        await request(`${path}?unassign=true`, { method: "DELETE" });
      }
      await refreshAfterBudgetItemChange();
    } catch (err) {
      error.value = err?.message || "Transaktion konnte nicht geloescht werden.";
    }
  };

  const createCategoryCorrection = async ({ categoryId, personId, month, actualAmount }) => {
    const numericAmount = Number(actualAmount);
    if (!categoryId) {
      error.value = "Bitte eine Kategorie waehlen.";
      return false;
    }
    if (!month) {
      error.value = "Bitte einen gueltigen Monat waehlen.";
      return false;
    }
    if (Number.isNaN(numericAmount)) {
      error.value = "Bitte einen gueltigen Betrag angeben.";
      return false;
    }
    error.value = "";
    try {
      await request("/api/budget-items/category-correction", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          categoryId,
          personId: personId ?? null,
          month,
          actualAmount: numericAmount
        })
      });
      await refreshAfterBudgetItemChange();
      return true;
    } catch (err) {
      error.value = err?.message || "Korrektur konnte nicht gespeichert werden.";
      return false;
    }
  };

  const categoryPathLabel = (categoryId) => {
    if (!categoryId) {
      return "Keine Kategorie";
    }
    const match = categories.value.find((category) => category.id === categoryId);
    return match?.name || "Keine Kategorie";
  };

  return {
    categories,
    persons,
    bankAccounts,
    budgetItems,
    summary,
    costSplit,
    summaryMonth,
    error,
    categorySaving,
    personSaving,
    budgetItemSaving,
    categoryOptions,
    incomeCategoryOptions,
    expenseCategoryOptions,
    fetchMasterData,
    fetchSummary,
    fetchCostSplit,
    fetchBudgetItems,
    refreshViewData,
    setSummaryMonth,
    createCategory,
    updateCategory,
    deleteCategory,
    createPerson,
    updatePerson,
    createBankAccount,
    updateBankAccount,
    deleteBankAccount,
    exportData,
    importData,
    fetchWealthBalances,
    createBankAccountBalance,
    deleteBankAccountBalance,
    createBankAccountBalancesBulk,
    fetchYearlySummary,
    fetchExpenseYearlySummary,
    fetchBudgetItemDueDates,
    fetchMonthlySummaryForMonth,
    createBudgetItem,
    moveBudgetItem,
    updateBudgetItem,
    deleteBudgetItem,
    overrideBudgetItemForMonth,
    changeBudgetItemValue,
    suspendBudgetItem,
    resumeBudgetItem,
    fetchBudgetItemHistory,
    deleteBudgetItemSuspension,
    createCategoryCorrection,
    categoryPathLabel,
    setPersonPassword
  };
};
