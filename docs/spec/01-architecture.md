# 01 — Architecture

## 1. Stack decision

**Elixir + Phoenix 1.8 + LiveView, full stack, in one app. Postgres. No separate SPA and no public API in the MVP.**

Why this is the fastest *and* steadiest option for one engineer:

| Concern | Phoenix LiveView | TS SPA + API (Next.js / Phoenix JSON) |
|---|---|---|
| Layers to build | 1: server-rendered, stateful UI | 3: API, client state, UI |
| Authorization | Checked once, on the server | On the server, *plus* a mirror on the client |
| Auth | `phx.gen.auth` (1.8): magic link, optional password, "sudo mode", **scopes** | Build it or buy it. Buying usually means a US identity provider |
| Multi-tenancy | Phoenix 1.8 **scopes** carry user + tenant through every context call | Hand-rolled |
| Real-time (sign-off queue, dashboards) | Built in (PubSub) | Extra infrastructure |
| Background jobs | Oban, using the same Postgres | Extra queue |
| Hosting footprint | 1 app + Postgres + object storage | 2 apps + more |

Trade-offs we accept:
- A native mobile app (Phase 4) will need a JSON API. Phoenix adds one cleanly on the same contexts. The context layer is designed API-ready: pure functions that take a `%Scope{}`.
- Fewer off-the-shelf UI components than React. Phoenix 1.8 ships Tailwind + daisyUI, which covers forms, tables and cards. Charts use a small JS hook.

**Considered and rejected for the MVP: the Ash Framework.** Its built-in policies, multi-tenancy and AI tooling fit this domain well. We still choose plain Phoenix contexts plus an explicit policy module, because:
1. Claude Code produces more reliable plain Ecto/Phoenix code.
2. Explicit queries are easier to audit for a health-data product.
3. There's less framework to learn while shipping. Revisit after Phase 1 if the policy code becomes repetitive.

## 2. Libraries

| Need | Library |
|---|---|
| Web/UI | Phoenix 1.8, LiveView, Tailwind, daisyUI (bundled) |
| DB | Ecto + Postgres 16+, `pg_trgm` for fuzzy name search |
| IDs | UUIDv7 (`uniq`): time-ordered, cannot be enumerated |
| Auth | `mix phx.gen.auth` (magic link + password). `nimble_totp` is the planned add-on if two-factor login is enabled (spec 08 §9) |
| Field encryption | `cloak_ecto` for NIF and other high-risk identifiers |
| Jobs | `oban`: emails, hash-chain checks, thumbnails, exports |
| Email | `swoosh` with the Brevo adapter (Brevo is EU-based) |
| Object storage | `ex_aws_s3` pointed at Clever Cloud Cellar (S3-compatible) |
| Images | `image` (libvips): thumbnails, **strip EXIF/GPS** on upload |
| Filtering/pagination | `flop` + `flop_phoenix` |
| i18n | `gettext` (pt-PT, en); `ex_cldr` for dates and numbers |
| Charts | Chart.js through a LiveView hook |
| Errors | `error_tracker`, which stores errors in our own Postgres, so no PII goes to a third-party SaaS |
| Testing | ExUnit, `phoenix_test` (feature tests), `stream_data` (property tests for policies), `ex_machina` |
| Quality | `credo`, `dialyxir`, `sobelow` (security), `mix_audit` |

## 3. Hosting

**Clever Cloud** (France), using its HDS-certified zone in Paris.

- French company with no US parent, so not exposed to the CLOUD Act. Its health-data hosting (HDS) certification covers the managed runtimes and PostgreSQL.
- HDS is French law and isn't required in Portugal. It's still an audited, health-specific certification that can be checked, and a strong selling point for clinics.
- Native Elixir runtime: `git push` deploys, with no Docker or Kubernetes to run. A one-person team can't afford ops time.
- Managed Postgres with daily backups, plus Cellar (S3-compatible) object storage, all on the same platform.
- **Confirm before signing:** that Cellar buckets fall within the HDS contract scope. If they don't, store photos in an HDS-covered Postgres large-object store or use FS Buckets, or pick Scaleway Object Storage in its HDS scope.

Runner-up: **Scaleway**. It's HDS-certified since July 2024, but you have to run containers yourself (Serverless Containers or Kapsule), and its HDS offering needs a Business support plan. Choose it if Clever Cloud's pricing or limits get in the way.

Environments: `dev` (local), `staging` (Clever Cloud, synthetic data only), `prod` (Clever Cloud HDS zone).

## 4. Application structure

```
lib/
  asthetix/                    # domain (no web dependencies)
    accounts/                  # users, tokens, sessions, login alerts (phx.gen.auth base)
    tenancy/                   # organisations, clinics, memberships, invitations
    patients/                  # patients, clinic_patients, linking, consents
    doctors/                   # doctor profiles, verification
    catalog/                   # procedures, products, body areas, techniques
    clinical/                  # visits, treatment items, notes, sign-offs, amendments
    media/                     # photos (upload, storage, signed URLs)
    ledger/                    # hash chain, verification
    audit/                     # access events, audit events
    search/                    # cross-entity search queries (Flop)
    reports/                   # dashboard aggregates
    exports/                   # patient export, CSV export
    policy.ex                  # single authorization module (see spec 03)
    scope.ex                   # %Scope{} definition
  asthetix_web/
    live/patient/…             # patient area
    live/doctor/…              # doctor area
    live/clinic/…              # clinic area (receptionist, manager, org admin)
    live/platform/…            # platform admin
priv/repo/migrations
priv/repo/seeds/catalog/*.exs  # seed catalogs
```

Rules (also in `CLAUDE.md`):
1. **Every public context function takes `%Scope{}` as its first argument.** No context reads or writes clinical data without one.
2. The web layer never calls `Repo` directly.
3. Context functions return `{:ok, _} | {:error, _}`. Authorization failures return `{:error, :forbidden}` and are logged.
4. One context owns each table. Other contexts go through its public API.

## 5. Request flow

```mermaid
sequenceDiagram
  participant B as Browser (LiveView)
  participant W as AsthetixWeb (on_mount)
  participant C as Context (e.g. Clinical)
  participant P as Policy
  participant R as Repo (tx + SET LOCAL)
  participant A as Audit
  B->>W: event / navigation
  W->>W: load %Scope{user, active_membership, clinic_ids}
  W->>C: Clinical.get_visit(scope, id)
  C->>P: authorize(scope, :view, visit)
  P-->>C: :ok | {:error, :forbidden}
  C->>R: query scoped to scope.clinic_ids (RLS session vars set)
  C->>A: record access_event (same tx)
  C-->>W: {:ok, visit}
```

## 6. Decision log

| # | Decision | Rationale | Revisit when |
|---|---|---|---|
| ADR-01 | Phoenix LiveView monolith | Speed for one engineer; a single place for authorization | Native app in Phase 4 needs an API |
| ADR-02 | Plain contexts + `Policy` module, not Ash | Claude Code reliability; explicit, auditable code | Policy code becomes repetitive |
| ADR-03 | Clever Cloud HDS (Paris) | EU-owned, HDS, native Elixir, PaaS | Cost or scale |
| ADR-04 | Shared schema with `clinic_id` + Postgres RLS | Simple migrations; RLS adds isolation at the DB level | Clinics with >10M items or contractual isolation needs |
| ADR-05 | Insert-only clinical tables + hash-chained ledger | User requirement ("as a ledger"); tamper evidence; history of amendments | — |
| ADR-06 | Brevo for email | EU provider | — |
| ADR-07 | Errors stored in our own DB (`error_tracker`) | No PII to third-party SaaS | Needs alerting/APM, then pick an EU APM |
| ADR-08 | AI provider (Phase 2d): Mistral La Plateforme (EU) by default, Claude on AWS Bedrock (EU region) as challenger, behind one adapter | Sovereignty consistent with ADR-03; choose on evals | Phase 2d start (see spec 06 §4) |
| ADR-09 | Org → Clinic tenancy from day one | Clinic groups are common; expensive to change later | — |
| ADR-10 | Separate `clinic_patients` from the global `patients` | Lets patients link across clinics without leaking that to the clinics | — |
| ADR-11 | One DB role for migrations and runtime, with `FORCE ROW LEVEL SECURITY` on every tenant table; boot fails if the role is a superuser or has `BYPASSRLS` (`Asthetix.DbGuard`) | Works whether or not the managed Postgres allows `CREATE ROLE`; the owner is still bound by FORCE RLS | **Provisional:** confirm on the staging add-on (docs/ops/staging.md). If `CREATE ROLE` is allowed, revisit a separate migration owner |
