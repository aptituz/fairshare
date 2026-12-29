# Statement import API design

The iOS app stores statements and transactions on the device. It uses the
existing bank-accounts.v1 capability to link accounts by IBAN and synchronize
classification rules. Saving a statement records the pending account link in
the local ledger first. Opening the ledger, returning to the app with it open,
or retrying a failed sync resumes the work.

Rule sync compares both copies with the last acknowledged server record.
Concurrent edits to the same rule favor the server and show a notice.
Amount rules are limited to EUR. Deleting only local data leaves server
rules intact. The separate all-device action deletes synchronized rules
for the linked account and requires connectivity.

The remaining sections describe a proposed booking API. No booking upload
route is active.

## Discovery

Use the existing authenticated GET /api/auth/me. Keep its JSON unchanged.
A client implementing the full normalized booking contract sends
`Fairshare-Capabilities: statement-import.v1`. Parse comma-separated tokens
across header lines, trim whitespace and match whole tokens exactly.

Only when the server implements and enables this version, the client offers
it and the user can import into Gemeinsam, return both response headers:

```http
Fairshare-Capabilities: statement-import.v1
Link: </api/statement-imports/v1>; rel="collection"; title="statement-import.v1"
```

Return Cache-Control: private, no-store and append Fairshare-Capabilities to
Vary. Omit both discovery headers for legacy clients, unknown versions and
disabled features. Never infer support from User-Agent or platform. Only
follow the expected same-origin relative path. Clear discovery on logout,
account or server change. Recheck after login and session restoration.
Absence of either header on an older server means local-only mode.

## Operations

Repeat the capability header on every operation. Apply a shared Spring
interceptor after authentication and before binding the request body.
Return 404 for missing, disabled or unsupported versions. Authentication
and account authorization remain mandatory even with a matching token.
A capability is a compatibility declaration, never proof of identity.
Document operations in a separate springdoc group for this version and
apply the same gate to its API description. Keep legacy documentation unchanged.

- POST /api/statement-imports/v1/preview accepts JSON with an authorized
  account ID, currency EUR and booked entries (ISO booking date, signed
  integer cents, description). Return counts, possible duplicates and a
  short-lived preview ID bound to user, account and payload. No ledger writes.
- POST /api/statement-imports/v1/confirm accepts the preview ID and an
  Idempotency-Key. Recheck ownership and duplicates transactionally.
  Replaying the same confirmation returns its original result. A changed
  ledger or expired preview requires a fresh preview (409).

Require explicit user confirmation before transmitting normalized data.
Never accept original files, credentials or statement images. Never log
payloads. No existing summary, login or export response gains transaction data.

## Contract tests before enabling

Verify old client/new server and new client/old server behavior, mixed
token lists, unsupported versions, direct calls without negotiation headers,
disabled sync, cross-account access, session changes, concurrent imports
and retries. Verify no file upload and no sync request before opt-in.
