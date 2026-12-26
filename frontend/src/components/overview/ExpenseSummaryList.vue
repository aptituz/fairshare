<!--
Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
SPDX-License-Identifier: GPL-3.0-only
-->

<template>
  <div class="d-flex flex-column ga-4">
    <template v-if="expenseGroups.length">
      <div v-for="group in expenseGroups" :key="group.personName">
        <div class="text-subtitle-2 font-weight-bold mb-2">
          {{ group.personName }}
        </div>
        <div class="d-flex flex-column ga-2">
          <v-expansion-panels variant="accordion" multiple>
            <v-expansion-panel
              v-for="category in group.categories"
              :key="category.categoryId ?? category.categoryName"
            >
              <template #title>
                <div class="d-flex align-center justify-space-between w-100">
                  <div class="d-flex align-center ga-1">
                    <span class="font-weight-medium" :class="categoryColorClass(category)">
                      {{ category.categoryName }}
                    </span>
                  </div>
                  <span :class="categoryColorClass(category)">
                    {{ formatCurrency(category.total) }}
                  </span>
                </div>
              </template>
              <template #text>
                <v-list density="compact">
                  <v-list-item
                    v-for="(item, index) in category.items"
                    :key="`${item.budgetItemId ?? item.name}-${item.isDue ? 'due' : 'reg'}-${index}`"
                  >
                    <v-list-item-title :class="expenseItemClass(item)">
                      <span>{{ item.name }}</span>
                    </v-list-item-title>
                    <template #append>
                      <span :class="expenseItemClass(item)">
                        {{ formatCurrency(item.monthlyAmount) }}
                      </span>
                    </template>
                  </v-list-item>
                </v-list>
              </template>
            </v-expansion-panel>
          </v-expansion-panels>
          <div class="d-flex align-center justify-space-between font-weight-bold">
            <span>{{ group.personName }} Gesamt</span>
            <span>{{ formatCurrency(group.total) }}</span>
          </div>
        </div>
      </div>
      <div class="d-flex align-center justify-space-between font-weight-bold">
        <span>Gesamthaushaltsausgaben</span>
        <span>{{ formatCurrency(summary?.totalHouseholdExpenditure) }}</span>
      </div>
    </template>
    <div v-else>Füge Ausgaben hinzu, um diese Liste zu füllen.</div>
  </div>
</template>

<script setup>
import { computed } from "vue";

const props = defineProps({
  summary: { type: Object, default: null },
  formatCurrency: { type: Function, required: true }
});

const expenseGroups = computed(() => props.summary?.expenseGroups || []);

const colorClassForAmount = (amount) => {
  const numeric = Number(amount || 0);
  if (numeric < 0) {
    return "text-green font-weight-medium";
  }
  if (numeric > 0) {
    return "text-red font-weight-medium";
  }
  return "";
};

const expenseItemClass = (item) => {
  if (item.frequency === "ONE_TIME" || item.isDue) {
    return colorClassForAmount(item.monthlyAmount);
  }
  return "";
};

const categoryColorClass = (category) => {
  if (!category.hasOneTimeOrDue) {
    return "";
  }
  return colorClassForAmount(category.oneTimeDelta);
};
</script>
