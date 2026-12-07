# M0 — Foundations: task breakdown

Milestone definition: spec 07 §2 (M0). One task = one PR, in this order. **Exception:** T0.1 and T0.2 ship together, because CI is the build machine when working from an environment without hex.pm access (the `codegen` workflow runs generators on a runner). Each PR references the spec sections it implements, and must pass `mix precommit` and CI.

**M0 is done when:** a user can register and log in on staging; a sign-in from a new device sends an alert email; the RLS fail-closed test passes; an `UPDATE` on an insert-only table raises in a test.

---

## T0.1 Scaffold
Spec: 01 §1–2, §4.
- `mix phx.new asthetix --binary-id` with Phoenix 1.8 and the latest stable Elixir/OTP. Pin them in `.tool-versions`.
- `Asthetix.Schema` macro: UUIDv7 primary keys (`uniq`), `@foreign_key_type :binary_id`, `timestamps(type: :utc_datetime_usec)`. Every schema uses it.
- Migration defaults: `config :asthetix, Asthetix.Repo, migration_primary_key: [type: :binary_id], migration_timestamps: [type: :utc_datetime_usec]`.
- Deps that need no config: `uniq`, `flop`, `flop_phoenix`, `cloak_ecto`, `hammer`, `phoenix_test`, `stream_data`, `ex_machina`, `credo`, `dialyxir`, `sobelow`, `mix_audit`. Libraries that need config or migrations are added by the task that configures them: `nimble_totp` (only if two-factor login is enabled), `error_tracker` and `ex_cldr` (T0.7), `oban` (first background job, M2).
- `mix precommit` alias: `format --check-formatted`, `credo --strict`, `sobelow --config`, `deps.audit`, `dialyzer`, `test`.
- Folder layout as in spec 01 §4 (empty context modules are fine).

**Done when:** `mix precommit` is green locally.

## T0.2 CI
Spec: 07 §4.
- GitHub Actions: Postgres 16 service, cache deps/_build/PLTs, run `mix precommit` steps as separate jobs (format+credo+sobelow+audit, dialyzer, test).
- Branch protection on `main`: CI required.

**Done when:** a PR shows all checks green.

## T0.3 Database guarantees: roles, RLS helpers, insert-only
Spec: 02 §5 rule 1, 03 §6.
- First migration: function `asthetix_forbid_mutation()` (raises on UPDATE/DELETE).
- `Asthetix.Migration` helpers:
  - `insert_only(table)`: attaches the trigger for UPDATE and DELETE.
  - `enable_rls(table, opts)`: `ENABLE` + `FORCE ROW LEVEL SECURITY` + a policy on `clinic_id = ANY (current_setting('asthetix.clinic_ids', true)::uuid[])`, plus an optional patient clause `patient_id = nullif(current_setting('asthetix.patient_id', true), '')::uuid`.
- Roles: `asthetix_owner` (migrations) and `asthetix_app` (runtime, no BYPASSRLS). **Check whether Clever Cloud's managed Postgres allows `CREATE ROLE`.** If not, use the single-role + `FORCE RLS` fallback (spec 03 §6) and write the ADR.
- Tests run as the app role (or with FORCE RLS on), never as a superuser, or the RLS tests pass for the wrong reason.

**Done when:** `UPDATE`/`DELETE` on an insert-only test table raises; a query with no settings returns 0 rows.

## T0.4 Audit context
Spec: 02 §7.
- Tables `access_events` and `audit_events`, both `insert_only`. `access_events` gets `enable_rls` with the clinic + patient clauses. `clinic_id` and `patient_id` stay plain UUIDs until M1 adds the FKs.
- `Audit.record_access(scope, action, resource, opts)` and `Audit.record_event(scope_or_nil, action, subject, metadata)`.
- `metadata` must never contain clinical payload. Add a test that rejects known clinical keys.

**Done when:** events insert inside a caller's transaction; RLS fail-closed test on `access_events` passes.

## T0.5 Scope + `Repo.scoped/2`
Spec: 03 §2, §6; 01 §4 rules.
- `mix phx.gen.auth` generates a scope module. Move it to `Asthetix.Scope` with the fields from spec 03 §2, and point `config :asthetix, :scopes` at it.
- `Repo.scoped(scope, fun)`: transaction + `set_config(..., true)` with bound params (spec 03 §6). An empty `clinic_ids` list becomes `'{}'`.
- Custom Credo check: public functions in `lib/asthetix/**` contexts must take `%Scope{}` as the first argument. Allowlist: `Accounts` auth functions, `Audit` internals, `Repo`.

**Done when:** a test proves settings don't leak between transactions (pool reuse); the Credo check flags a fixture module.

## T0.6 Authentication
Spec: 03 §1.
- `mix phx.gen.auth Accounts User users --live` (magic link + password, sudo mode).
- Password policy: at least 12 characters; reject entries in a committed common/breached list `priv/security/common_passwords.txt` (no network lookups).
- `user_devices` (spec 02 §2) + new-device detection on login → `login.new_device` audit event + email (Swoosh; local mailbox in dev). The email has an "end all sessions" link (signed, single use).
- Rate limiting (`hammer`, ETS backend): per IP and per email on login and magic-link requests; progressive delay after 5 failures; temporary lockout + email after 10.
- Session timeouts: absolute + idle, configurable per role (role-specific values apply once M1 adds memberships; for now, user-level defaults).
- `login.success` / `login.failure` audit events.
- Seam: `Accounts.authenticate/2` → `Accounts.second_factor_required?/1` (returns `false`).
- Keep the `phx.gen.auth` protection against first-time magic-link login on unconfirmed accounts with a password.

**Done when:** feature tests for registration, login, magic link, lockout and new-device email pass (AC-1.3).

## T0.7 i18n, errors, PII hygiene
Spec: 01 §2; 05 §5 (Logging row).
- Gettext with `pt_PT` (default for the pilot) and `en`; locale plug (user setting → `Accept-Language` → default). No hard-coded user-facing strings in the generated auth screens: extract them.
- `ex_cldr` for dates and numbers.
- `error_tracker` mounted for the platform admin only (route guarded; a placeholder guard until M1).
- `config :phoenix, :filter_parameters` adds `name`, `full_name`, `email`, `phone`, `nif`, `notes`, `body`, `batch_number`; Logger metadata allowlist only.

**Done when:** UI switches language; a test asserts those params are filtered in logs.

**As built (PR #6):**
- Locale order is `?locale=` (pt_PT/en allowlist) → session → `Accept-Language` → `pt_PT`. A per-user language setting arrives with the profile screen in M1 and slots in before the session.
- `ex_cldr` is deferred to M3 (dashboards), the first screen that formats dates and numbers for display. Until then, emails print UTC timestamps.
- CSP is set by `AsthetixWeb.CSP` with a per-request script nonce (`@csp_nonce`), no `unsafe-inline` for scripts, `frame-ancestors 'none'`. Styles keep `'unsafe-inline'` (LiveView/topbar style attributes). The sobelow `Config.CSP` ignore stays, because sobelow only recognises CSP set through `put_secure_browser_headers`.
- `error_tracker` lives at `/platform/errors` behind `AsthetixWeb.PlatformAdmin`: a confirmed user whose email is in `PLATFORM_ADMIN_EMAILS`. Others get a 404 and an `authz.denied` audit event. M1 replaces the allowlist with platform roles.
- `AsthetixWeb.ErrorFilter` stores only request method, path (token-like segments redacted), LiveView module and event name. It drops params, query, headers, IP and event params. Exception messages are stored as-is, so exceptions must not interpolate personal data; re-check at the M5 gate.
- CI fails if `.pot` files are stale (`mix gettext.extract --check-up-to-date`).

## T0.8 Staging on Clever Cloud
Spec: 01 §3.
- Clever Cloud: Elixir app + PostgreSQL add-on + Cellar add-on (EU region, standard zone; staging holds **synthetic data only**).
- Env: `SECRET_KEY_BASE`, `PHX_HOST`, `DATABASE_URL` (injected), Cellar vars (injected), `CLOAK_KEY`.
- Run migrations on deploy; deploy `main` automatically after CI.
- Staging email: Swoosh local adapter + `/dev/mailbox` behind basic auth (no real sending until Brevo is set up in M5).
- Record the T0.3 role outcome in an ADR.

**Done when:** the M0 done-when holds **on staging**.

---

## Kickoff prompt (local Claude Code)

> Read `CLAUDE.md`, `docs/spec/01-architecture.md`, `docs/spec/03-access-control.md` and `docs/tasks/M0-foundations.md`. Implement **T0.1** only, on branch `m0/t01-scaffold`. Follow the task's "Done when". Run `mix precommit` before finishing, then summarise what you did and any spec ambiguity you hit. Don't start T0.2.

Then repeat for T0.2 … T0.8, one task per session/branch.
