# AutoLedger API Reference

The FastAPI application publishes the authoritative OpenAPI document at
`/openapi.json` and interactive Swagger UI at `/docs`. Run the app locally to
open `http://127.0.0.1:8002/docs`.

All protected routes require `Authorization: Bearer <access_token>` unless
they use the refresh-session cookie. Request and response models are defined
in `backend/schemas.py`, `backend/commerce_schemas.py`, and `backend/auth.py`.
Database values and credentials must not be copied into support logs.

## Authentication and account management

| Method | Path | Access / notes |
|---|---|---|
| `GET` | `/api/auth/status` | Public setup status. |
| `POST` | `/api/auth/bootstrap` | Public, one-time initialization of the existing Admin account. |
| `POST` | `/api/auth/login` | Public; returns a short-lived access token and, when the proposed auth migration is installed, an HttpOnly refresh cookie. |
| `POST` | `/api/auth/register` | Public read-only Viewer registration. |
| `GET` | `/api/auth/me` | Authenticated current account. |
| `GET` | `/api/auth/businesses` | Authenticated user's active memberships and effective role permissions. |
| `POST` | `/api/auth/businesses` | Platform Super Admin only; creates a business and grants the creator Business Owner membership. |
| `PATCH` | `/api/auth/me` | Authenticated display-name update. |
| `POST` | `/api/auth/password` | Authenticated password change; requires token-version schema. |
| `POST` | `/api/auth/refresh` | Rotates the refresh cookie; returns `503` until its proposed table is installed. |
| `POST` | `/api/auth/logout` | Revokes the refresh cookie when present and clears it. |
| `GET` | `/api/auth/roles` | Super Admin permission required; requires the proposed RBAC schema. |
| `PUT` | `/api/auth/roles/{role_id}/permissions` | Super Admin permission required; replaces that role's permission grants. |
| `GET` | `/api/auth/users` | Requires `users.manage` and an active `X-Business-ID`; lists only that business's members. |
| `POST` | `/api/auth/users` | Requires `users.manage` and an active `X-Business-ID`; creates a global Viewer account and grants the requested role only in that business. |
| `GET` | `/api/auth/users/{user_id}` | Requires `users.manage`; target must be an active member of the selected business. |
| `PATCH` | `/api/auth/users/{user_id}` | Requires `users.manage`; role hierarchy is enforced and the final active Business Owner is protected. |

Super Admin is a platform-level role. Business Owner, Admin, Manager,
Accountant, Staff, and Viewer permissions are evaluated against the selected
business membership. Only a platform Super Admin can create a new business;
that account receives Business Owner membership in the new workspace.

## Vehicles, lifecycle records, and reports

| Method | Path | Access / notes |
|---|---|---|
| `GET` | `/api/health` | Public database health check. |
| `GET` | `/api/dashboard` | Authenticated operational summary. Verification User is denied. |
| `GET` | `/api/search?q=...` | Search vehicles and owners; Verification User is denied. |
| `GET` | `/api/vehicles` | Search/filter and paginate the existing vehicle registry. |
| `POST` | `/api/vehicles` | Requires `vehicles.manage`; creates a vehicle and available inventory row in the selected business. Its acquisition cost remains unknown. |
| `GET` | `/api/vehicles/{vehicle_id}` | Vehicle detail. |
| `PUT` | `/api/vehicles/{vehicle_id}` | Requires `vehicles.manage`; vehicle must belong to the selected business. |
| `DELETE` | `/api/vehicles/{vehicle_id}` | Requires `vehicles.delete`; only available, unreferenced inventory can be removed. |
| `POST` | `/api/vehicles/{vehicle_id}/transfer` | Requires `owners.manage`; records an ownership transfer within the selected business. |
| `GET` | `/api/vehicles/{vehicle_id}/history` | Business-scoped ownership, service, repair, mileage, inspection, document, and verification history. |
| `GET` | `/api/records/{resource}` | Paginated business-scoped owners, ownership, service, repair, mileage, inspection, document, verification, and audit lists. |
| `GET` | `/api/records/{resource}/{record_id}` | Single ledger record; resource must belong to the selected business. |
| `POST` | `/api/records/{resource}` | Requires the resource's business permission; creates a record for the selected business. |
| `PATCH` | `/api/records/{resource}/{record_id}` | Requires the resource's business permission; record must belong to the selected business. |
| `DELETE` | `/api/records/{resource}/{record_id}` | Requires the resource's business permission; immutable history is not directly deletable. |
| `GET` | `/api/reports/vehicles.csv` | Operational vehicle export. |
| `GET` | `/api/reports/vehicles/{vehicle_id}.pdf` | Printable vehicle history. |

## Business partners and commerce

These endpoints depend on the Phase 4/7 schema. The required commerce tables
and business membership table are present on the currently configured
`autoledger_db`; the application does not apply migrations at startup. On a
database missing required tables, columns, or triggers, commerce endpoints
return an explicit `503` migration gate. No `503` response should be
interpreted as an empty successful result.

| Method | Path | Access / notes |
|---|---|---|
| `GET` | `/api/suppliers` | Authorized read roles; supports search and inactive filtering. |
| `POST` | `/api/suppliers` | Admin, Super Admin, Business Owner, or Manager. |
| `GET` | `/api/suppliers/{supplier_id}` | Authorized read roles. |
| `GET` | `/api/suppliers/{supplier_id}/purchases` | Authorized read roles; commerce schema required. |
| `PATCH` | `/api/suppliers/{supplier_id}` | Partner managers. |
| `PATCH` | `/api/suppliers/{supplier_id}/active` | Partner managers; Phase 7 schema required. |
| `GET` | `/api/customers` | Authorized read roles; supports search and inactive filtering. |
| `POST` | `/api/customers` | Admin, Super Admin, Business Owner, or Manager. |
| `GET` | `/api/customers/{customer_id}` | Authorized read roles. |
| `GET` | `/api/customers/{customer_id}/sales` | Authorized read roles; commerce schema required. |
| `PATCH` | `/api/customers/{customer_id}` | Partner managers. |
| `PATCH` | `/api/customers/{customer_id}/active` | Partner managers; Phase 7 schema required. |
| `GET` | `/api/purchases` and `/api/purchases/{purchase_id}` | Authorized read roles; commerce schema required. |
| `POST` | `/api/purchases` | Business transaction managers; commerce schema required. Replaying a matching business-scoped `purchase_reference` returns the existing purchase (`200`); reusing it with different details returns `409`. |
| `GET` | `/api/sales` and `/api/sales/{sale_id}` | Authorized read roles; commerce schema required. |
| `POST` | `/api/sales` | Business transaction managers; commerce schema required. Replaying a matching business-scoped `sale_reference` returns the existing sale (`200`); reusing it with different details returns `409`. |
| `GET` | `/api/inventory` and `/api/inventory/{vehicle_id}` | Authorized read roles; commerce schema required. |
| `POST` | `/api/inventory/{vehicle_id}` | Inventory managers. |
| `PATCH` | `/api/inventory/{vehicle_id}` | Inventory managers; constrained status transitions only. |
| `GET` | `/api/payments` and `/api/payments/{payment_id}` | Authorized read roles; commerce schema required. |
| `POST` | `/api/payments` | Business Owner, Admin, or Accountant permission; supports idempotency keys when migration is installed. |
| `PATCH` | `/api/payments/{payment_id}` | Payment managers. |
| `GET` | `/api/sales/{sale_id}/invoice.pdf` | Authorized financial-read roles; completed sale required. |
| `GET` | `/api/payments/{payment_id}/receipt.pdf` | Authorized financial-read roles; completed payment required. |
| `GET` | `/api/purchases/{purchase_id}/document.pdf` | Authorized purchase and invoice-read roles; received purchase required. |
| `GET` | `/api/reports/financial?date_from=YYYY-MM-DD&date_to=YYYY-MM-DD` | Authorized financial-read roles; date bounds are optional and inclusive. Transaction totals and gross profit use the selected period; outstanding balances are current. |

Payment rows with `PENDING` status can be completed or marked failed through
`PATCH /api/payments/{payment_id}`. Completing a pending payment revalidates the
parent transaction balance before committing.

All new business operations use parameterized SQL and require `X-Business-ID`
for an active membership. Commerce reads and writes are scoped to that
business. Purchase and sale writes
run transactionally; sale creation locks inventory in stable vehicle-ID
order. A unique sale item plus inventory status and workflow triggers prevent
concurrent duplicate sale of a currently stocked vehicle. Customers are never
automatically converted to owners, and commerce sales do not rewrite the
separate ownership ledger.

**Tenant rollout:** additive migration `008_business_tenant_scope.sql` has been
applied and validated on both the isolated test database and the configured
live database (PostgreSQL port 2005). The live migration preserved the existing
vehicle, inventory, purchase, sale, and payment row counts. Unmatched legacy
and global audit entries remain unscoped rather than being attributed to a
business without evidence. Business creation, membership administration, and
tenant-aware lifecycle/audit routes have isolated API coverage. Authenticated
browser verification remains outstanding until a session is available in the
shared browser.

## Error behavior

Common statuses are `401` for missing/invalid authentication, `403` for
unauthorized roles, `404` for missing resources, `409` for duplicate or
conflicting state, `422` for request/constraint validation, and `503` for an
unavailable database or an unapplied proposed schema. Database error details
are logged server-side; HTTP responses avoid returning credentials or raw SQL.
