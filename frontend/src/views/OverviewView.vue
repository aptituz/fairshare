<!--
Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
SPDX-License-Identifier: GPL-3.0-only
-->

<template>
  <v-row>
    <v-col cols="12" md="7">
      <OverviewIntroCard />
    </v-col>
    <v-col cols="12" md="5">
      <OverviewTotalsCards :summary="summary" :formatCurrency="formatCurrency" />
    </v-col>
  </v-row>

  <v-row class="mt-6">
    <v-col cols="12">
    <MonthlySummaryCard
      :summary="summary"
      :formatCurrency="formatCurrency"
    />
    </v-col>
  </v-row>
</template>

<script setup>
import OverviewIntroCard from "../components/overview/OverviewIntroCard.vue";
import OverviewTotalsCards from "../components/overview/OverviewTotalsCards.vue";
import MonthlySummaryCard from "../components/overview/MonthlySummaryCard.vue";

const props = defineProps({
  summary: { type: Object, default: null },
  formatCurrency: { type: Function, required: true }
});
</script>
