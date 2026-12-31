/*
 * Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
 * SPDX-License-Identifier: GPL-3.0-only
 */

import { ref } from "vue";

const apiBase = import.meta.env.VITE_API_BASE_URL || "http://localhost:8080";
export const TOKEN_KEY = "fairshare.jwt";
export const BANK_ACCOUNTS_CAPABILITY_HEADER = "Fairshare-Capabilities";
export const BANK_ACCOUNTS_CAPABILITY_TOKEN = "bank-accounts.v1";

export const bankAccountsSupported = ref(false);
let bankAccountsPath = "/api/bank-accounts";

let refreshPromise = null;

const hasCapabilityToken = (headerValue, token) =>
  Boolean(
    headerValue &&
      headerValue
        .split(",")
        .map((part) => part.trim())
        .includes(token)
  );

const resolveBasePath = (base) => {
  try {
    const parsed = new URL(base, "http://localhost");
    return parsed.pathname.replace(/\/+$/, "");
  } catch {
    return "";
  }
};

const apiBasePath = resolveBasePath(apiBase);

const parseCollectionLinkPath = (linkHeader) => {
  if (!linkHeader) {
    return null;
  }
  const match = linkHeader.match(/<([^>]+)>;\s*rel="collection"/i);
  if (!match) {
    return null;
  }
  const candidate = match[1].trim();
  if (!candidate.startsWith("/") || candidate.startsWith("//")) {
    return null;
  }
  if (apiBasePath && candidate.startsWith(`${apiBasePath}/`)) {
    return candidate.slice(apiBasePath.length);
  }
  return candidate;
};

export const bankAccountsHeaders = () =>
  bankAccountsSupported.value
    ? { [BANK_ACCOUNTS_CAPABILITY_HEADER]: BANK_ACCOUNTS_CAPABILITY_TOKEN }
    : {};

export const bankAccountsEndpoint = () =>
  bankAccountsSupported.value ? bankAccountsPath : "/api/savings-accounts";

const readRequestError = async (response, path, method) => {
  const text = await response.text();
  const requestId = response.headers.get("X-Request-ID");
  let details;
  try { details = JSON.parse(text); } catch { /* Plain-text error. */ }
  const error = new Error(`${details?.message || text || `Request failed with ${response.status}`} (${method} ${path.split("?")[0]}${requestId ? `; request ID: ${requestId}` : ""})`);
  error.code = details?.code;
  return error;
};

// Do not include credentials, bodies or query parameters in diagnostics.
const reportFailure = (response, path, method, phase) => {
  console.warn("Fairshare API request failed", {
    method,
    path: path.split("?")[0],
    status: response.status,
    requestId: response.headers.get("X-Request-ID"),
    phase
  });
};

export const getStoredToken = () =>
  typeof window !== "undefined" ? window.localStorage.getItem(TOKEN_KEY) : null;

export const hasStoredToken = () => Boolean(getStoredToken());

export const setStoredToken = (token) => {
  if (typeof window !== "undefined") {
    window.localStorage.setItem(TOKEN_KEY, token);
  }
};

export const clearStoredToken = () => {
  bankAccountsSupported.value = false;
  bankAccountsPath = "/api/bank-accounts";
  if (typeof window !== "undefined") {
    window.localStorage.removeItem(TOKEN_KEY);
  }
};

export const refreshAccessToken = async () => {
  if (refreshPromise) {
    return refreshPromise;
  }
  refreshPromise = (async () => {
    const response = await fetch(`${apiBase}/api/auth/refresh`, {
      method: "POST",
      credentials: "include"
    });
    if (!response.ok) {
      reportFailure(response, "/api/auth/refresh", "POST", "refresh");
      clearStoredToken();
      return false;
    }
    const payload = await response.json().catch(() => null);
    if (!payload?.token) {
      clearStoredToken();
      return false;
    }
    setStoredToken(payload.token);
    return true;
  })();
  try {
    return await refreshPromise;
  } finally {
    refreshPromise = null;
  }
};

const shouldRetryOnUnauthorized = (path) => ![
  "/api/auth/login",
  "/api/auth/setup",
  "/api/auth/refresh",
  "/api/auth/status"
].includes(path);

export const requestJson = async (path, options = {}, allowRefreshRetry = true) => {
  const { headers: optionHeaders, skipAuth = false, ...fetchOptions } = options;
  const token = skipAuth ? null : getStoredToken();
  const isMe = path === "/api/auth/me" && (!fetchOptions.method || fetchOptions.method === "GET");
  const headers = {
    ...(isMe ? { [BANK_ACCOUNTS_CAPABILITY_HEADER]: BANK_ACCOUNTS_CAPABILITY_TOKEN } : {}),
    ...(optionHeaders || {}),
    ...(token ? { Authorization: `Bearer ${token}` } : {})
  };

  const response = await fetch(`${apiBase}${path}`, {
    ...fetchOptions,
    headers,
    credentials: "include"
  });

  if (!response.ok) {
    reportFailure(response, path, fetchOptions.method || "GET", allowRefreshRetry ? "initial" : "retry");
  }

  if (response.status === 401 && allowRefreshRetry && shouldRetryOnUnauthorized(path)) {
    const refreshed = await refreshAccessToken();
    if (refreshed) {
      return requestJson(path, options, false);
    }
  }

  if (!response.ok) {
    throw await readRequestError(response, path, fetchOptions.method || "GET");
  }
  if (isMe) {
    const advertised = hasCapabilityToken(
      response.headers.get(BANK_ACCOUNTS_CAPABILITY_HEADER),
      BANK_ACCOUNTS_CAPABILITY_TOKEN
    );
    const linkPath = parseCollectionLinkPath(response.headers.get("Link"));
    if (advertised && linkPath) {
      bankAccountsSupported.value = true;
      bankAccountsPath = linkPath;
    } else {
      bankAccountsSupported.value = false;
      bankAccountsPath = "/api/bank-accounts";
    }
  }
  if (response.status === 204) {
    return null;
  }
  return response.json();
};
