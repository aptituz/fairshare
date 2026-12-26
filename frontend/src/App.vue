<!--
Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
SPDX-License-Identifier: GPL-3.0-only
-->

<template>
  <v-dialog v-model="authDialogOpen" persistent max-width="520">
    <AuthView
      :setupRequired="setupRequired"
      :loading="authLoading"
      :error="authError"
      :onSetup="setup"
      :onLogin="login"
      @authenticated="handleAuthenticated"
    />
  </v-dialog>
  <AppShell
    v-if="isAuthenticated"
    :currentView="currentView"
    :currentSubView="currentSubView"
    :datenerfassungNavItems="datenerfassungNavItems"
    :summary="summary"
    :summaryMonth="summaryMonth"
    :showMonthSelector="showMonthSelector"
    :currentUsername="currentUsername"
    :currentName="currentName"
    :onChangePassword="changePassword"
    :onLogout="logout"
    @navigate="handleNavigate"
    @month-change="handleMonthChange"
  >
    <v-alert v-if="error" type="error" variant="tonal" class="mb-6">
      {{ error }}
    </v-alert>

    <OverviewView
      v-if="currentView === 'overview'"
      :summary="summary"
      :formatCurrency="formatCurrency"
    />

    <JahresuebersichtView
      v-else-if="currentView === 'jahresuebersicht'"
      :summaryMonth="summaryMonth"
      :fetchYearlySummary="fetchYearlySummary"
      :fetchMonthlySummaryForMonth="fetchMonthlySummaryForMonth"
      :formatCurrency="formatCurrency"
    />

    <KostenverteilungView
      v-else-if="currentView === 'kostenverteilung'"
      :summary="costSplit"
      :formatCurrency="formatCurrency"
    />

    <VermoegenView
      v-else-if="currentView === 'vermoegen'"
      :savingsAccounts="savingsAccounts"
      :summaryMonth="summaryMonth"
      :fetchWealthBalances="fetchWealthBalances"
      :createSavingsAccountBalance="createSavingsAccountBalance"
      :deleteSavingsAccountBalance="deleteSavingsAccountBalance"
      :createSavingsAccountBalancesBulk="createSavingsAccountBalancesBulk"
      :formatCurrency="formatCurrency"
    />

    <DatenerfassungView
      v-else-if="currentView === 'datenerfassung'"
      :currentSubView="currentSubView"
      :persons="persons"
      :budgetItems="budgetItems"
      :summaryMonth="summaryMonth"
      :fetchBudgetItems="fetchBudgetItems"
      :fetchExpenseYearlySummary="fetchExpenseYearlySummary"
      :fetchBudgetItemDueDates="fetchBudgetItemDueDates"
      :budgetItemSaving="budgetItemSaving"
      :incomeCategoryOptions="incomeCategoryOptions"
      :expenseCategoryOptions="expenseCategoryOptions"
      :formatCurrency="formatCurrency"
      :categoryPathLabel="categoryPathLabel"
      :createBudgetItem="createBudgetItem"
      :updateBudgetItem="updateBudgetItem"
      :deleteBudgetItem="deleteBudgetItem"
      :overrideBudgetItemForMonth="overrideBudgetItemForMonth"
      :changeBudgetItemValue="changeBudgetItemValue"
      :suspendBudgetItem="suspendBudgetItem"
      :resumeBudgetItem="resumeBudgetItem"
      :fetchBudgetItemHistory="fetchBudgetItemHistory"
      :deleteBudgetItemSuspension="deleteBudgetItemSuspension"
      :createCategoryCorrection="createCategoryCorrection"
      :createCategory="createCategory"
    />

    <StammdatenView
      v-else-if="currentView === 'stammdaten'"
      :currentSubView="currentSubView"
      :incomeCategoryOptions="incomeCategoryOptions"
      :expenseCategoryOptions="expenseCategoryOptions"
      :persons="persons"
      :savingsAccounts="savingsAccounts"
      :summaryMonth="summaryMonth"
      :categorySaving="categorySaving"
      :personSaving="personSaving"
      :createCategory="createCategory"
      :updateCategory="updateCategory"
      :deleteCategory="deleteCategory"
      :createPerson="createPerson"
      :updatePerson="updatePerson"
      :setPersonPassword="setPersonPassword"
      :createSavingsAccount="createSavingsAccount"
      :updateSavingsAccount="updateSavingsAccount"
      :deleteSavingsAccount="deleteSavingsAccount"
      :exportData="exportData"
      :importData="importData"
    />
  </AppShell>
</template>

<script setup>
import { computed, onMounted, ref, watch } from "vue";
import { useRoute, useRouter } from "vue-router";
import AppShell from "./components/AppShell.vue";
import OverviewView from "./views/OverviewView.vue";
import JahresuebersichtView from "./views/JahresuebersichtView.vue";
import KostenverteilungView from "./views/KostenverteilungView.vue";
import DatenerfassungView from "./views/DatenerfassungView.vue";
import StammdatenView from "./views/StammdatenView.vue";
import VermoegenView from "./views/VermoegenView.vue";
import AuthView from "./views/AuthView.vue";
import { useAuth } from "./composables/useAuth";
import { useBudgetData } from "./composables/useBudgetData";

const {
  persons,
  savingsAccounts,
  budgetItems,
  summary,
  costSplit,
  summaryMonth,
  error,
  categorySaving,
  personSaving,
  budgetItemSaving,
  incomeCategoryOptions,
  expenseCategoryOptions,
  fetchMasterData,
  fetchSummary,
  fetchCostSplit,
  fetchBudgetItems,
  refreshViewData,
  createCategory,
  updateCategory,
  deleteCategory,
  createPerson,
  updatePerson,
  createSavingsAccount,
  updateSavingsAccount,
  deleteSavingsAccount,
  exportData,
  importData,
  fetchWealthBalances,
  createSavingsAccountBalance,
  deleteSavingsAccountBalance,
  createSavingsAccountBalancesBulk,
  fetchYearlySummary,
  fetchExpenseYearlySummary,
  fetchBudgetItemDueDates,
  fetchMonthlySummaryForMonth,
  createBudgetItem,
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
  setSummaryMonth,
  setPersonPassword
} = useBudgetData();

const {
  ready: authReady,
  setupRequired,
  loading: authLoading,
  error: authError,
  fetchStatus,
  setup,
  login,
  restoreSession,
  fetchMe,
  changePassword,
  logout: logoutSession,
  hasToken,
} = useAuth();

const isAuthenticated = ref(false);
const authDialogOpen = ref(false);
const currentUsername = ref("");
const currentName = ref("");

const route = useRoute();
const router = useRouter();

const currentView = computed(() => {
  if (route.name === "wealth") {
    return "vermoegen";
  }
  if (route.name === "year-overview") {
    return "jahresuebersicht";
  }
  if (route.name === "cost-split") {
    return "kostenverteilung";
  }
  if (route.name === "income" || route.name === "expenses") {
    return "datenerfassung";
  }
  if (route.name === "master-data") {
    return "stammdaten";
  }
  return "overview";
});

const currentSubView = computed(() => {
  if (route.name === "income" || route.name === "expenses") {
    const scope = route.params.scope || "shared";
    const section = route.name === "income" ? "income" : "expenses";
    return `${section}/${scope}`;
  }
  if (route.name === "master-data") {
    return route.params.section || "categories";
  }
  return "income/shared";
});

const showMonthSelector = computed(() => route.meta?.showMonthSelector ?? true);

const datenerfassungNavItems = computed(() => {
  const items = [
    { key: "income/shared", title: "Gemeinsame Einnahmen" },
    { key: "expenses/shared", title: "Gemeinsame Ausgaben" }
  ];
  persons.value
    .slice()
    .sort((a, b) => a.name.localeCompare(b.name))
    .forEach((person) => {
      items.push({ key: `income/person/${person.id}`, title: `Einnahmen ${person.name}` });
      items.push({ key: `expenses/person/${person.id}`, title: `Ausgaben ${person.name}` });
    });
  return items;
});

const currencyFormatter = new Intl.NumberFormat("de-DE", {
  style: "currency",
  currency: "EUR"
});

const formatCurrency = (value) => {
  if (value === null || value === undefined || value === "") {
    return "—";
  }
  const numeric = typeof value === "string" ? Number(value) : Number(value);
  if (Number.isNaN(numeric)) {
    return String(value);
  }
  return currencyFormatter.format(numeric);
};

const ensureActiveViewLoaded = async (view) => {
  if (!isAuthenticated.value) {
    return;
  }
  if (view === "overview" && !summary.value) {
    await fetchSummary();
  } else if (view === "kostenverteilung" && !costSplit.value) {
    await fetchCostSplit();
  }
};

const handleMonthChange = async (value) => {
  setSummaryMonth(value);
  await refreshViewData(currentView.value);
};

const handleNavigate = ({ view, subView }) => {
  if (view === "kostenverteilung") {
    router.push({ name: "cost-split" });
    return;
  }
  if (view === "jahresuebersicht") {
    router.push({ name: "year-overview" });
    return;
  }
  if (view === "vermoegen") {
    router.push({ name: "wealth" });
    return;
  }
  if (view === "datenerfassung") {
    const nextSubView = subView || "income/shared";
    if (nextSubView.startsWith("income/")) {
      router.push({ name: "income", params: { scope: nextSubView.replace(/^income\//, "") } });
      return;
    }
    if (nextSubView.startsWith("expenses/")) {
      router.push({ name: "expenses", params: { scope: nextSubView.replace(/^expenses\//, "") } });
      return;
    }
    router.push({ name: "income", params: { scope: "shared" } });
    return;
  }
  if (view === "stammdaten") {
    router.push({ name: "master-data", params: { section: subView || "categories" } });
    return;
  }
  router.push({ name: "overview" });
};

const refreshIfAuthenticated = async () => {
  if (isAuthenticated.value) {
    const me = await fetchMe();
    if (!me) {
      isAuthenticated.value = false;
      return;
    }
    currentUsername.value = me.username;
    currentName.value = me.name;
    await fetchMasterData();
    await ensureActiveViewLoaded(currentView.value);
  }
};

const handleAuthenticated = async () => {
  isAuthenticated.value = true;
  authDialogOpen.value = false;
  await refreshIfAuthenticated();
};

const logout = async () => {
  await logoutSession();
  isAuthenticated.value = false;
  currentUsername.value = "";
  currentName.value = "";
};

onMounted(async () => {
  await fetchStatus();
  await restoreSession();
  isAuthenticated.value = hasToken();
  authDialogOpen.value = !isAuthenticated.value;
  if (!isAuthenticated.value) {
    router.replace({ name: "overview" });
    return;
  }
  await refreshIfAuthenticated();
});

watch(currentView, (view) => {
  ensureActiveViewLoaded(view);
});

watch(isAuthenticated, (value) => {
  authDialogOpen.value = !value;
  if (!value && authReady.value) {
    router.replace({ name: "overview" });
  }
});
</script>
