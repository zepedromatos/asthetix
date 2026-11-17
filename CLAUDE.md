# CLAUDE.md — Asthetix

Asthetix is a practice platform for aesthetic-medicine clinics: patients, doctors and clinic staff with role-specific views over a ledger of procedures, products, batches and body areas. It handles **special-category health data** (GDPR art. 9, Portuguese Lei 58/2019). Correctness of access control matters more than anything else.

## Read first
- `docs/prd.md` — what and why
- `docs/spec/01-architecture.md` — stack, structure, decisions (ADRs)
- `docs/spec/02-domain-model.md` — tables, ledger rules
- `docs/spec/03-access-control.md` — auth, scopes, permission matrix, RLS
- `docs/spec/04-features.md` — screens and acceptance criteria
- `docs/spec/05-compliance.md` — legal requirements mapped to the design
- `docs/spec/06-later-phases.md` — design notes for Phases 2a–4 (don't build yet; don't block)
- `docs/spec/07-delivery-plan.md` — phased roadmap (§1), Phase 1 milestones and definition of done
- `docs/spec/08-legal-research.md` — legal findings behind the compliance decisions + the pre-rollout gate

The spec is the source of truth. If code and spec disagree, or the spec is ambiguous, **ask or update the spec before writing code.**

## Stack
Elixir, Phoenix 1.8, LiveView, Ecto, Postgres, Oban, Swoosh (Brevo), Tailwind + daisyUI, Gettext (pt-PT, en). Hosted on Clever Cloud (EU, HDS). No SPA, no public API in the MVP.

## Non-negotiable rules
1. **Every public context function takes `%Asthetix.Scope{}` as its first argument.** Never read or write tenant data without a scope.
2. **Authorization goes through `Asthetix.Policy`.** `authorize/3` for single resources, `scope_query/3` for lists. Never hand-roll access filters in contexts or LiveViews.
3. **All DB access to tenant data runs inside `Repo.scoped(scope, fn -> ... end)`**, which sets the RLS session variables. No `Repo` calls from `AsthetixWeb`.
4. **Clinical tables are insert-only.** Never `Repo.update`/`Repo.delete` on `visits`, `treatment_items`, `visit_notes`, `photos`, `signoffs`, `amendments`, `consents`, `access_events`, `audit_events`, `ledger_events`. Corrections insert a new row with `supersedes_id` plus an `amendments` row. Every clinical insert also appends a `ledger_events` row in the same transaction (`Ledger.append/3`).
5. **Log reads.** Every read of clinical data (record, photo, search result, export) writes an `access_events` row via `Audit.record_access/3`.
6. **Patients see signoff snapshots only**, never live drafts or unsigned amendments.
7. **Receptionist assigns must not contain clinical fields.** Load only what the role may see.
8. **No PHI in logs, errors, emails, URLs or test fixtures from production.** Use synthetic data only. Emails link to the app and never contain health details.
9. **Every user-facing string goes through Gettext** (pt-PT and en).
10. **Every new context function, route or tool ships with its policy test** (table-driven and, for list queries, a cross-tenant property test).
11. Photos: strip EXIF before storing; serve only through short-lived signed URLs after a policy check.
12. Don't add a third-party service that receives personal data without an ADR in `docs/spec/01-architecture.md` (EU-based, with a DPA).

## Conventions
- Contexts: `lib/asthetix/<context>/`. One context owns each table.
- Return `{:ok, value} | {:error, reason}`. Authorization failure → `{:error, :forbidden}` (logged as `authz.denied`).
- Primary keys: UUIDv7. Timestamps: `utc_datetime_usec`.
- Migrations: use the `insert_only/1` and `enable_rls/1` helpers for new tenant tables. Denormalize `clinic_id` onto child tables.
- Toxin units are product-specific: never sum quantities across products.
- Tests: `mix test`. Feature tests use `phoenix_test`. Factories in `test/support/factory.ex`.

## Commands
```bash
mix setup                 # deps, db, seeds
mix phx.server
mix test
mix precommit             # format, credo --strict, sobelow, dialyzer, test
mix asthetix.verify_ledger
mix asthetix.import --clinic <id> --mapping priv/import/<clinic>/mapping.exs --dry-run
```
