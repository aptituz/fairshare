<!--
Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
SPDX-License-Identifier: GPL-3.0-only
-->

<template>
  <v-card>
    <v-card-title>Bankkonten</v-card-title>
    <v-card-subtitle>Verwalte Konten, IBANs und ordne sie Personen zu.</v-card-subtitle>
    <v-card-text>
      <v-menu>
        <template #activator="{ props }">
          <v-btn color="primary" v-bind="props">Aktionen</v-btn>
        </template>
        <v-list density="compact">
          <v-list-item @click="openAccountDialog">
            <v-list-item-title>Konto hinzufuegen</v-list-item-title>
          </v-list-item>
        </v-list>
      </v-menu>
    </v-card-text>
    <v-divider />
    <v-list density="compact">
      <v-list-item v-for="account in bankAccounts" :key="account.id">
        <div v-if="editingAccountId === account.id" class="w-100">
          <v-text-field
            v-model="editingAccountName"
            label="Name"
            density="compact"
            hide-details
          />
          <v-select
            v-model="editingOwnerId"
            label="Inhaber"
            :items="ownerOptions"
            item-title="name"
            item-value="id"
            density="compact"
            hide-details
          />
          <v-text-field
            v-if="bankAccountsSupported"
            v-model="editingIban"
            label="IBAN (optional)"
            placeholder="DE89 3704 0044 0532 0130 00"
            density="compact"
            hide-details
            autocomplete="off"
          />
          <v-text-field
            v-model="editingStartDate"
            label="Startdatum"
            type="date"
            density="compact"
            hide-details
            autocomplete="off"
            required
          />
          <v-text-field
            v-model="editingEndDate"
            label="Enddatum"
            type="date"
            density="compact"
            hide-details
            autocomplete="off"
          />
          <div class="d-flex ga-2 mt-2">
            <v-btn size="small" color="primary" @click="saveAccountEdit(account.id)">
              Speichern
            </v-btn>
            <v-btn size="small" variant="text" @click="cancelAccountEdit">
              Abbrechen
            </v-btn>
          </div>
        </div>
        <template v-else>
          <v-list-item-title>
            <span style="cursor: pointer;" @click="startAccountEdit(account)">
              {{ account.name }}
            </span>
          </v-list-item-title>
          <v-list-item-subtitle>
            {{ ownerName(account.ownerId) }}
          </v-list-item-subtitle>
          <v-list-item-subtitle v-if="account.iban">
            IBAN: {{ formatIban(account.iban) }}
          </v-list-item-subtitle>
          <v-list-item-subtitle v-if="account.startDate || account.endDate">
            {{ accountDateLabel(account) }}
          </v-list-item-subtitle>
        </template>
        <template #append>
          <div class="d-flex align-center ga-2">
            <v-chip size="small">#{{ account.id }}</v-chip>
            <v-btn
              size="small"
              variant="text"
              icon
              @click.stop="deleteAccount(account.id)"
            >
              <v-icon icon="mdi-delete" size="small" />
            </v-btn>
          </div>
        </template>
      </v-list-item>
    </v-list>
    <v-dialog v-model="accountDialogOpen" max-width="520">
      <v-card>
        <v-card-title>Neues Bankkonto</v-card-title>
        <v-card-text>
          <v-form @submit.prevent="submitAccount">
            <v-text-field
              v-model="newAccountName"
              label="Name"
              placeholder="Girokonto oder Ruecklage"
              required
            />
            <v-select
              v-model="newOwnerId"
              label="Inhaber"
              :items="ownerOptions"
              item-title="name"
              item-value="id"
            />
            <v-text-field
              v-if="bankAccountsSupported"
              v-model="newIban"
              label="IBAN (optional)"
              placeholder="DE89 3704 0044 0532 0130 00"
              autocomplete="off"
            />
            <v-text-field
              v-model="newStartDate"
              label="Startdatum"
              type="date"
              autocomplete="off"
              required
            />
            <v-text-field
              v-model="newEndDate"
              label="Enddatum"
              type="date"
              autocomplete="off"
            />
          </v-form>
        </v-card-text>
        <v-card-actions>
          <v-spacer />
          <v-btn variant="text" @click="accountDialogOpen = false">Abbrechen</v-btn>
          <v-btn color="primary" @click="submitAccount">Hinzufuegen</v-btn>
        </v-card-actions>
      </v-card>
    </v-dialog>
  </v-card>
</template>

<script setup>
import { computed, ref, watch } from "vue";
import { bankAccountsSupported } from "../../composables/authHttp";

const props = defineProps({
  bankAccounts: { type: Array, required: true },
  persons: { type: Array, required: true },
  createBankAccount: { type: Function, required: true },
  updateBankAccount: { type: Function, required: true },
  summaryMonth: { type: String, required: true },
  deleteBankAccount: { type: Function, required: true }
});

const ownerOptions = computed(() => [
  { id: null, name: "Gemeinsam" },
  ...props.persons
]);

const newAccountName = ref("");
const newOwnerId = ref(null);
const newIban = ref("");
const newStartDate = ref("");
const newEndDate = ref("");
const accountDialogOpen = ref(false);
const editingAccountId = ref(null);
const editingAccountName = ref("");
const editingOwnerId = ref(null);
const editingIban = ref("");
const editingStartDate = ref("");
const editingEndDate = ref("");

const submitAccount = async () => {
  const success = await props.createBankAccount(
    newAccountName.value,
    newOwnerId.value,
    newStartDate.value,
    newEndDate.value,
    newIban.value
  );
  if (success) {
    newAccountName.value = "";
    newOwnerId.value = null;
    newIban.value = "";
    newStartDate.value = "";
    newEndDate.value = "";
    accountDialogOpen.value = false;
  }
};

const ownerName = (ownerId) => {
  if (ownerId == null) {
    return "Gemeinsam";
  }
  return props.persons.find((person) => person.id === ownerId)?.name || "Gemeinsam";
};

const startAccountEdit = (account) => {
  editingAccountId.value = account.id;
  editingAccountName.value = account.name;
  editingOwnerId.value = account.ownerId ?? null;
  editingIban.value = account.iban || "";
  editingStartDate.value = formatDate(account.startDate);
  editingEndDate.value = formatDate(account.endDate);
};

const cancelAccountEdit = () => {
  editingAccountId.value = null;
  editingAccountName.value = "";
  editingOwnerId.value = null;
  editingIban.value = "";
  editingStartDate.value = "";
  editingEndDate.value = "";
};

const saveAccountEdit = async (id) => {
  const success = await props.updateBankAccount(
    id,
    editingAccountName.value,
    editingOwnerId.value,
    editingStartDate.value,
    editingEndDate.value,
    editingIban.value
  );
  if (success) {
    cancelAccountEdit();
  }
};

const deleteAccount = async (id) => {
  if (!window.confirm("Bankkonto wirklich loeschen?")) {
    return;
  }
  await props.deleteBankAccount(id);
};

const openAccountDialog = () => {
  accountDialogOpen.value = true;
};

const defaultStartDate = computed(() =>
  props.summaryMonth ? `${props.summaryMonth}-01` : ""
);

watch(
  () => props.summaryMonth,
  (value, previous) => {
    if (!accountDialogOpen.value) {
      return;
    }
    const previousDefault = previous ? `${previous}-01` : "";
    const nextDefault = value ? `${value}-01` : "";
    if (!newStartDate.value || newStartDate.value === previousDefault) {
      newStartDate.value = nextDefault;
    }
  }
);

watch(accountDialogOpen, (open) => {
  if (!open) {
    return;
  }
  newAccountName.value = "";
  newOwnerId.value = null;
  newIban.value = "";
  newStartDate.value = defaultStartDate.value;
  newEndDate.value = "";
});

const formatIban = (value) =>
  String(value || "")
    .replace(/\s+/g, "")
    .replace(/(.{4})/g, "$1 ")
    .trim();

const formatDate = (value) => {
  if (!value) {
    return "";
  }
  return String(value).slice(0, 10);
};

const accountDateLabel = (account) => {
  const start = formatDate(account.startDate) || "offen";
  const end = formatDate(account.endDate) || "offen";
  return `Gueltig: ${start} – ${end}`;
};
</script>
