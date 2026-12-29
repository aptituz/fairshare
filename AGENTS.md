Project: Fairshare

Description:
A simple budget planner that lets users define recurring income and expense transactions,
assign them to categories and view a monthly budget summary showing:
- total income
- expenses grouped by category
- monthly net result

Tech Stack:
- Backend: Kotlin + Spring Boot + REST API
- Database: PostgreSQL (schema managed by Liquibase)
- Frontend: Vue.js
- Docker Compose to run backend + frontend

Coding conventions:
- Business logic should be covered by tests.
- Each Kotlin class should have its own file.
- All Kotlin code must be ktlint-clean.
- All API endpoints must be documented with springdoc OpenAPI annotations.
- Definition of done: all API filters must use repository-level filtering (no in-memory filtering).
- Controllers should stay lean by delegating business logic to service classes.
- Organize backend code into packages by responsibility (controller, service, repo, model, dto).
- Use Liquibase for schema changes; avoid Hibernate auto-DDL.
- Keep frontends dumb: all logic must go to the backend unless absolutely necessary to be in the frontend; frontend renders results only.
- Extract mapping logic to dedicated mapper components.
- Use custom domain-specific exceptions and handle them in a centralized `@ControllerAdvice`. Avoid throwing `ResponseStatusException` from services.
- Frontend: keep `frontend/src/App.vue` minimal; put UI in view components and shared logic in composables.

Core API:
- GET/POST /api/categories
- GET/POST /api/budget-items
- POST /api/budget-items/category-correction
- POST /api/budget-items/{id}/month-override
- GET/POST /api/persons
- GET /api/budget/monthly-summary

Financial data and test fixtures:
- Never copy, stage, commit, or publish real financial records or extracts in this repository. This includes bank statements, CSVs, screenshots, PDFs, exports, OCR text, logs, and redacted or anonymized copies. Keep originals outside all worktrees.
- Use only fully synthetic data invented from scratch. Reproduce format and layout in test source, generate files in temporary storage, and remove them after testing. Never embed real identifiers, names, addresses, balances, or transaction data from a sample in source or documentation.
- Review staged changes for sensitive content before committing. Never force-add ignored financial files.
