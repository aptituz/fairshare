<!--
Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
SPDX-License-Identifier: GPL-3.0-only
-->

<template>
  <v-list density="compact">
    <template v-if="incomeGroups.length">
      <div v-for="group in incomeGroups" :key="group.personName" class="mb-4">
        <div class="text-subtitle-2 font-weight-bold mb-2">
          {{ group.personName }}
        </div>
        <div class="d-flex flex-column ga-2">
          <div
            v-for="item in group.items"
            :key="item.budgetItemId ?? item.name"
            class="d-flex align-center justify-space-between"
          >
            <div class="d-flex align-center ga-1">
              <span :class="item.frequency === 'ONE_TIME' ? 'text-blue font-weight-medium' : ''">
                {{ item.name }}
              </span>
              <span v-if="item.frequency === 'ONE_TIME'" class="text-blue font-weight-bold">*</span>
            </div>
            <span :class="item.frequency === 'ONE_TIME' ? 'text-blue font-weight-medium' : ''">
              {{ formatCurrency(item.monthlyAmount) }}
            </span>
          </div>
          <div class="d-flex align-center justify-space-between font-weight-bold">
            <span>{{ group.personName }} Gesamt</span>
            <span>{{ formatCurrency(group.total) }}</span>
          </div>
        </div>
      </div>
      <div class="d-flex align-center justify-space-between font-weight-bold">
        <span>Gesamthaushaltseinkommen</span>
        <span>{{ formatCurrency(summary?.totalHouseholdIncome) }}</span>
      </div>
    </template>
    <v-list-item v-else>
      <v-list-item-title>Füge Einnahmen hinzu, um diese Liste zu füllen.</v-list-item-title>
    </v-list-item>
  </v-list>
</template>

<script setup>
import { computed } from "vue";

const props = defineProps({
  summary: { type: Object, default: null },
  formatCurrency: { type: Function, required: true }
});

const incomeGroups = computed(() => props.summary?.incomeGroups || []);
</script>
