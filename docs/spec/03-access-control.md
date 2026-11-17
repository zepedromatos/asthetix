# 03 — Authentication, Authorization and Tenancy

## 1. Authentication

| User type | Login | Session |
|---|---|---|
| Patient | Magic link (default) or password | 14 days, with "remember me" |
| Doctor, receptionist, manager, org admin | Password + magic link fallback | 12 h, idle timeout 30 min |
| Platform admin | Password | 8 h, idle timeout 15 min |

**Two-factor login is not in the MVP** (product decision, 2026-11-17). No Portuguese rule found names it explicitly. The residual risk is real, though: the Barreiro Montijo decision cited weak authentication, and Lei 58/2019 art. 29(7)(b) foresees a portaria setting "prior authentication requirements" that I found no evidence of being published. This is re-decided at the pre-rollout gate (spec 08 §9). Until then, these compensating controls apply:

- **Password policy:** at least 12 characters, checked against a local list of common or breached passwords (no third-party lookup). No forced rotation.
- **New-device alerts:** a sign-in from an unknown device (`user_devices`) sends an email: "New sign-in to your Asthetix account", with time, approximate location from the IP, and a one-click "end all sessions" link.
- **Rate limiting and lockout:** on login and magic-link requests (per IP + per email), using `hammer` or a Postgres-backed counter. Progressive delay after 5 failures; temporary lockout with an email notice after 10.
- **Short sessions** for staff and doctors (table above). The user can see and end active sessions from their profile.
- **Seam for later:** all login flows go through `Accounts.authenticate/2`, which calls `Accounts.second_factor_required?(user)` (returns `false` for now). Turning on authenticator-app codes later is additive: `nimble_totp`, a `totp_secret` column, an enrolment screen, and no changes elsewhere.

Details:
- Base: `mix phx.gen.auth Accounts User users --live` (Phoenix 1.8). It provides magic links, optional passwords and **sudo mode**.
- **Sudo mode** (re-authentication within the last 10 min) is required for: CSV export, patient data export, ending a membership, changing email/password, bulk attestation, and the platform admin's doctor verification.
- On every login, record `login.success` / `login.failure` audit events.
- **Mixed magic link + password trap:** keep the `phx.gen.auth` default that refuses a first-time magic-link login on an unconfirmed account that has a password set (it prevents account pre-hijacking).

## 2. Scope

```elixir
defmodule Asthetix.Scope do
  defstruct [
    :user,               # %User{}
    :context,            # :patient | {:membership, %Membership{}} | :platform
    :patient_id,         # when context == :patient
    :doctor_id,          # when the active membership is a doctor membership
    :clinic_ids,         # clinics the active context can touch (list)
    :organization_id,
    :role,               # :patient | :doctor | :receptionist | :manager | :org_admin | :platform_admin
    :request_id, :ip_hash, :channel   # :ui | :export | :agent | :import
  ]
end
```

- A user picks an **active context** after login, if they have more than one (e.g. "Dr. Ana @ Clínica Lumière" vs "Ana as a patient"). The context lives in the session. Switching contexts writes an audit event.
- `on_mount` hooks build the scope on every LiveView mount and **re-check that the membership is still active** each time. Ending a membership broadcasts on PubSub to disconnect live sessions immediately (`AsthetixWeb.Endpoint.broadcast("user_sessions:#{user_id}", "disconnect", %{})`).

## 3. Care relationship (doctor visibility)

A doctor can see a `clinic_patient` at clinic C only if **all** of these hold:
1. The doctor has an **active** `doctor` membership at C, and
2. a current (not voided) `visit` exists at C where `responsible_doctor_id = doctor` and `clinic_patient_id = that patient`, in any status.

Then the doctor sees **all of that patient's records at C**: other doctors' signed visits included, because clinical safety needs prior injections and products. Drafts by other doctors are excluded.

To set up the relationship before a first treatment, a manager or the doctor creates a `consultation` visit (from Phase 2b, a confirmed booking). Creating it writes an audit event.

**Professional log:** after `active_until`, the doctor loses the rule above at that clinic. They keep `Doctors.professional_log(scope)`, which reads only:
`visit.occurred_at, clinic.name, procedure_type, product, batch_number, quantity, unit, body_area, laterality, technique` + `clinic_patient.clinic_ref` + initials,
for visits where `responsible_doctor_id = them`. Nothing else is included: no notes, photos, birth date or contact details.

## 4. Permission matrix

Legend: ✅ allowed · ⛔ denied · "own" = only where the care relationship holds / their own data.

| Capability | Patient | Doctor | Receptionist | Manager | Org admin | Platform admin |
|---|---|---|---|---|---|---|
| See own timeline (signed snapshots, all clinics) | ✅ | — | — | — | — | ⛔ |
| See own access log | ✅ | — | — | — | — | ⛔ |
| Export own data | ✅ | — | — | — | — | ⛔ |
| Edit own contact details | ✅ | ✅ (own profile) | ✅ | ✅ | ✅ | ✅ |
| List clinic patients (name, ref, birth date, contact) | ⛔ | own | ✅ | ✅ | ✅ (all org clinics) | ⛔ |
| Create/edit clinic patient admin data | ⛔ | ⛔ | ✅ | ✅ | ✅ | ⛔ |
| Invite patient | ⛔ | ⛔ | ✅ | ✅ | ✅ | ⛔ |
| See visit list (date, doctor, kind) | ⛔ | own | ✅ | ✅ | ✅ | ⛔ |
| See clinical detail (items, notes, photos) | ⛔ (snapshots only) | own | ⛔ | ✅ | ✅ | ⛔ |
| Create visit + items (signed) | ⛔ | own clinic, self as responsible | ⛔ | ⛔ | ⛔ | ⛔ |
| Draft visit for a doctor | ⛔ | ⛔ | ⛔ (Q1) | ✅ | ✅ | ⛔ |
| Sign / amend | ⛔ | own (responsible doctor) | ⛔ | amend drafts only | amend drafts only | ⛔ |
| Upload photos | ⛔ | own | ⛔ | ✅ (on drafts) | ✅ | ⛔ |
| Search clinical (procedure/product/batch/area) | ⛔ | own patients | ⛔ | ✅ | ✅ | ⛔ |
| Batch recall lookup | ⛔ | ⛔ | ⛔ | ✅ | ✅ | ⛔ |
| CSV export | ⛔ | ⛔ | ⛔ | ✅ (sudo) | ✅ (sudo) | ⛔ |
| Dashboards | ⛔ | own activity | ⛔ | clinic | org | platform metrics (no PHI) |
| Invite doctors/staff, end memberships | ⛔ | ⛔ | ⛔ | ✅ (own clinic) | ✅ | ⛔ |
| Normalize free-text items | ⛔ | own | ⛔ | ✅ | ✅ | ⛔ |
| Create orgs/clinics, verify doctors | ⛔ | ⛔ | ⛔ | ⛔ | ⛔ | ✅ |
| Bulk-attest imported records | ⛔ | clinical director only | ⛔ | ⛔ | ⛔ | ⛔ |

**Platform admins never get clinical access.** A support break-glass procedure isn't in the MVP. If it's ever needed, it requires a time-boxed grant approved by a clinic manager and shown in the patient's access log.

## 5. Policy module

One module, pure functions, exhaustively tested:

```elixir
defmodule Asthetix.Policy do
  @spec authorize(Scope.t(), action :: atom(), resource :: term()) :: :ok | {:error, :forbidden}
  # e.g. authorize(scope, :view_clinical, %Visit{})
  #      authorize(scope, :sign, %Visit{})
  #      authorize(scope, :export_csv, %Clinic{})

  @spec scope_query(Ecto.Queryable.t(), Scope.t(), purpose :: atom()) :: Ecto.Query.t()
  # Returns the query narrowed to what the scope can see for that purpose.
  # Contexts MUST build list queries through scope_query/3.
end
```

- `authorize/3` is for single resources, `scope_query/3` for lists. They share the same rule definitions, so list and detail views can't disagree.
- Every `{:error, :forbidden}` writes an `audit_event` (`authz.denied`).
- **Tests:** a table-driven test enumerates every (role × action × resource relation) cell of §4. A property test (StreamData) builds random multi-clinic worlds and asserts that no scope ever sees a row from a clinic outside `scope.clinic_ids`, or from a patient outside the care relationship.

## 6. Database-level isolation (RLS)

Defence in depth. The application policy stays the primary control.

- The app connects as the `asthetix_app` role (no `BYPASSRLS`, not the table owner). Migrations run as `asthetix_owner`.
- Every clinic-scoped table has `clinic_id` and the policy
  `USING (clinic_id = ANY (current_setting('asthetix.clinic_ids', true)::uuid[]))`.
  Patient-context reads go through `SECURITY DEFINER` SQL functions that filter by `current_setting('asthetix.patient_id')`.
- `Asthetix.Repo.scoped(scope, fun)` opens a transaction and sets the session variables before `fun`, using `SELECT set_config('asthetix.clinic_ids', $1, true), set_config('asthetix.patient_id', $2, true)`. These are bound parameters with `is_local = true` (the same effect as `SET LOCAL`); never interpolate values into the SQL. Every context read and write goes through it. With no settings, RLS returns zero rows, so it fails closed.
- **Fallback if the managed Postgres doesn't allow creating roles** (check on Clever Cloud in M0): the app and migrations share one role, and every tenant table uses `ALTER TABLE … FORCE ROW LEVEL SECURITY`, so RLS applies to the table owner too. Record the outcome as an ADR.
- RLS covers clinic separation only. Care-relationship and role rules stay in `Policy` (too dynamic for clean RLS).
- A CI test connects as `asthetix_app` without settings and asserts that every clinic-scoped table returns 0 rows.

## 7. Tenancy rules

- **Between organisations:** strict separation, enforced in the app and in RLS.
- **Between clinics of the same organisation:** staff see only their own clinic. Org admins see every clinic in their organisation. Patients are **not** merged across clinics of the same organisation in the staff views: each clinic has its own `clinic_patient`. (Open question Q2 in the PRD.)
- **The patient context** is the only place where data from several organisations comes together, and it's read-only.
