# AutoLedger repair package notes

This package is a code-level repair based on the supplied ZIP. It does not connect to or modify the user's live PostgreSQL database.

## Changes in this package

1. `backend/security.py`: if the optional `role_permissions` table exists but contains no rows for a role, the application now falls back to the reviewed role defaults. If one or more persisted permissions exist, they still only narrow the application role ceiling. Legacy roles remain denied. This addresses the common unseeded-permission-catalog condition without granting permissions beyond the role policy.
2. `tests/test_auth.py`: added assertions for empty permission rows and the role-default fallback.
3. `backend/chatbot.py`: the read-only assistant now includes business-scoped stock counts and asking-value totals from `vehicle_inventory` when the table has the required tenant columns. Transaction-derived inventory remains explicitly labelled as inferred and is used only when authoritative tenant-scoped inventory is unavailable.
4. `frontend/index.html`: bumped the static JavaScript cache version so browsers request the updated frontend script.
5. `db/diagnostics/001_commerce_readiness_read_only.sql`: added a read-only diagnostic for inventory tables, required columns, role permissions and business memberships. It makes no database changes.

## Important database finding from the supplied archive

The included `AutoLedger_Database_Audit.txt` is a snapshot, not a live database connection. In that snapshot it lists 16 public tables, with `suppliers` (2 rows), `customers` (2 rows), `purchases` (0 rows), and `sales` (0 rows), but does not list `purchase_items`, `sale_items`, `vehicle_inventory`, `payments`, `businesses`, or `business_memberships`. The live database may have changed since that audit was generated. Run the read-only diagnostic SQL above against the current `autoledger_db` before deciding which migrations are needed.

## What is not claimed as completed

- No PostgreSQL migration was executed.
- No live user membership or role was changed.
- No OpenAI API key was created or inserted into `.env`.
- No live API request or browser test was possible from this package-only session.

The repository already contains commerce API routes, commerce frontend pages, and a read-only AI assistant UI/API. Those features still require the matching database schema, an active business membership with the required role permissions, and `OPENAI_API_KEY` in the local `.env` for actual AI responses.

## Safety

The original `.env` was excluded from the repair archive. Existing database scripts marked `PROPOSED — NOT EXECUTED` were not run or modified. Keep PostgreSQL port `2005` unchanged. Back up the live database before any approved migration.
