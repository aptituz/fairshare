<!--
Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
SPDX-License-Identifier: GPL-3.0-only
-->

<template>
  <v-card>
    <v-card-title>Monatsübersicht</v-card-title>
    <v-card-subtitle>Monatliche Auswertung der wiederkehrenden Posten.</v-card-subtitle>
    <v-card-text class="text-caption">* markiert Einmalposten in diesem Monat.</v-card-text>
    <v-divider class="my-4" />
    <div class="d-flex flex-column ga-6">
      <v-sheet class="pa-4" border rounded>
        <div class="text-subtitle-1 font-weight-bold mb-3">Einnahmen</div>
        <IncomeSummaryList :summary="summary" :formatCurrency="formatCurrency" />
      </v-sheet>
      <v-sheet class="pa-4" border rounded>
        <div class="text-subtitle-1 font-weight-bold mb-3">Ausgaben</div>
        <ExpenseSummaryList
          :summary="summary"
          :formatCurrency="formatCurrency"
        />
      </v-sheet>
    </div>
  </v-card>
</template>

<script setup>
import IncomeSummaryList from "./IncomeSummaryList.vue";
import ExpenseSummaryList from "./ExpenseSummaryList.vue";

const props = defineProps({
  summary: { type: Object, default: null },
  formatCurrency: { type: Function, required: true }
});
</script>
