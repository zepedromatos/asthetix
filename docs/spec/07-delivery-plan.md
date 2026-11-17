# 07 — Delivery Plan

Built by one engineer with Claude Code. One milestone at a time, each one deployable to staging. Every milestone ends with its acceptance tests green and a working demo.

## 1. Roadmap

| Phase | Contents | Depends on | Entry | Exit | Size |
|---|---|---|---|---|---|
| **1 — MVP and pilot** | M0–M5 (§2) | — | Now | Clinic works a full day in production; go-live checks G1–G9 have evidence | ~5–8 months (sum of M0–M5) |
| **1.5 — Pilot stabilisation** | Fixes, pilot feedback, copy, performance, open PRD questions (Q1, Q2, Q5) | 1 | Go-live | 4 consecutive weeks with no blocking issue; PRD §7 success metrics measured | S–M |
| **2a — Notifications** | Generic notifications framework; access digest moved onto it; "new record" and follow-up emails | 1.5 | Phase 1.5 exit | Templates live in pt-PT/en; preferences screen; delivery monitored | S |
| **2b — Booking** | Appointments, availability, iCal feed, reminders, check-in creates the visit | 2a | 2a exit + **legal re-check** | Pilot clinic runs its calendar in Asthetix for 2 weeks | L |
| **2c — Forms** | Consent and questionnaire templates, sent on appointment confirmation, simple e-signature | 2b | 2b exit + **legal re-check** (signature type) | Signed consent attached to visits for every injectable procedure | M |
| **2d — AI assistant (read-only)** | Eval set, provider choice, chat for all roles, agent access logging | M4 (search/report contexts) | Phase 1.5 exit + **DPIA updated** + **legal re-check** | Eval targets met; AI disclosure shown; agent accesses in the patient log | M–L |
| **3 — Second clinic and commercial readiness** | DPO appointed, assisted clinic onboarding with in-app DPA acceptance, subscription billing, monitoring/alerting, external pen test, EHDS scope decision | 1.5 (2a–2d not required) | Pilot proven (PRD §7 metrics) + **legal re-check** | Second clinic live with no code changes specific to it | L |
| **4 — Expansion** | Payments/invoicing integration, AI actions, two-way calendar sync, SMS, body map, patient-controlled sharing, mobile API/app, self-service clinic sign-up | Per item (spec 06) | By demand | Per item | — |

**Reading the table**
- **Order:** 1 → 1.5 → 2a → 2b → 2c is a strict chain. **2d can run in parallel** with 2a–2c, since it only needs M4. **3 can start any time after 1.5** and is driven by commercial timing, not features. Phase 4 items are picked one at a time.
- **Size** is a rough solo + Claude Code estimate. S ≈ 1–2 weeks, M ≈ 3–5 weeks, L ≈ 6–10 weeks. Re-estimate after M0 using the real pace.
- **Legal re-check** = repeat gate items G1 + G3 from spec 08 §9 (research update + lawyer/DPO review), limited to what the phase changes. A phase that changes the processing doesn't start without it.
- Only Phase 1 is broken down into milestones. **Each later phase gets its milestone breakdown in this file when it starts**, using its design notes in spec 06.

## 2. Phase 1 milestones

### M0 — Foundations
- `mix phx.new asthetix --binary-id`, Phoenix 1.8, Postgres. Configure UUIDv7 primary keys.
- CI (GitHub Actions): `mix format --check-formatted`, `credo --strict`, `sobelow`, `mix_audit`, `dialyzer`, tests (with Postgres service).
- Clever Cloud: staging app + Postgres + Cellar; deploy from `main` to staging.
- `phx.gen.auth` (LiveView, magic link + password) + sudo mode + password policy + new-device sign-in alerts + session timeouts.
- `Scope` struct, `Repo.scoped/2` (with `SET LOCAL`), DB roles (`asthetix_owner`, `asthetix_app`), RLS helper migration macro.
- `asthetix_forbid_mutation()` trigger + migration helper `insert_only(table)`.
- `audit_events`, `access_events`, `Audit` context.
- Gettext pt-PT/en setup; locale plug; `error_tracker`; Logger PII filter.
- **Done when:** a user can register and log in on staging; a sign-in from a new device sends an alert email; the RLS fail-closed test passes; an `UPDATE` on an insert-only table raises in a test.

### M1 — Tenancy and people
- Organisations, clinics, memberships, invitations; platform admin screens.
- Doctors + verification queue.
- `patients` / `clinic_patients`, invite + link + merge flow (spec 02 §3).
- Context picker; `on_mount` scope + membership re-check; PubSub disconnect when a membership ends.
- `Policy` skeleton + table-driven tests for the M1 actions.
- Receptionist patient list/create/edit/invite.
- **Done when:** AC-1.1, AC-1.2, AC-1.3, AC-4.2 pass; property test "no cross-clinic visibility" passes for patients and memberships.

### M2 — Catalog and clinical ledger
- Catalog schemas + seeds (global; pt-PT/en names).
- Visits, treatment items, visit notes, signoffs (with snapshot), amendments; `current_*` views.
- Ledger chain (advisory lock, hashing) + nightly verifier (Oban).
- Fast entry form (doctor); draft form (manager); sign queue; amendment flow with diff view.
- Photos: upload → strip EXIF → thumbnail → Cellar; signed URL viewer.
- Batch rules, implant fields, free-text flag.
- **Done when:** AC-3.2 passes; amending a signed visit keeps the patient snapshot unchanged until it's re-signed (AC-2.2); the verifier detects a manually tampered row in a test DB.

### M3 — Role views
- Patient timeline (from snapshots), visit detail, implants page, access log, profile/consents.
- Doctor home, patients (care relationship), patient record, professional log, clinic switcher.
- Manager patient record; receptionist visit list (no clinical fields in assigns).
- Access-event logging on every clinical read (UI channel).
- Access digest email job (weekly/immediate) + cross-clinic linking consent screen.
- **Done when:** AC-2.1, AC-2.3, AC-2.4, AC-3.1, AC-3.3, AC-4.1 pass; the full permission matrix test (spec 03 §4) is green.

### M4 — Search, exports, dashboards
- `Search.items/2` with Flop; grouped modes; URL-synced filters; search_result access events.
- Batch recall screen.
- CSV export (sudo, Oban, single-use link); patient self-export (JSON + printable).
- Dashboards (clinic, org, doctor) with Chart.js hook + table fallback.
- Normalization queue.
- **Done when:** recall on 100k seeded items returns in < 2 s on staging; export files contain only in-scope rows (test); dashboards match fixture totals.

### M5 — Pilot readiness
- Importer (spec 04 §7): dry run, reconcile, production run, bulk attestation.
- Production environment in the HDS zone; signed DPA with Clever Cloud (HDS contract); Brevo DPA.
- **Pre-rollout legal gate G1–G9 (spec 08 §9). Blocking:** re-run the legal research, two-factor decision, lawyer/DPO review, DPIA, contracts, privacy notices, records of processing, breach runbook, restore test.
- Security pass: dependency audit, `sobelow` clean, manual authz review of every route, rate limits, session timeouts, backup **restore test**.
- pt-PT copy review with the clinic; onboarding session; feedback channel.
- **Done when:** every gate item G1–G9 has evidence in `docs/compliance/`; the clinic team records a full day of real treatments in production; every patient imported or created has an invite queued; the restore test is documented.

Rough sizes: M0 M, M1 M, M2 L, M3 M, M4 M, M5 M. M5 also waits on outside parties (lawyer, clinic DPIA sign-off, contracts), so start those requests during M3.

## 3. Phases 1.5–4

Scope, dependencies and exit criteria are in the roadmap (§1). Design notes are in spec 06. When a phase starts, add its milestones here in the same format as §2: scope bullets + "Done when".

## 4. Testing strategy

| Layer | What | Tooling |
|---|---|---|
| Policy | Every cell of the permission matrix; property tests for tenant isolation and the care relationship | ExUnit, StreamData |
| DB guarantees | RLS fail-closed; insert-only triggers; ledger verification | ExUnit against real Postgres |
| Contexts | Business rules (batch required, signoff snapshot, merge flow, membership end) | ExUnit + ExMachina |
| LiveView/features | Acceptance criteria from spec 04 | `phoenix_test` |
| Security | Static analysis, dependency CVEs | `sobelow`, `mix_audit` |
| Performance | Seed 100k items / 10k patients; recall + search timings | Custom mix task on staging |

Rule: **a PR that adds a context function, route or tool must add its policy test.** CI fails if a public context function lacks `%Scope{}` as its first argument (custom Credo check).

## 5. Working with Claude Code

- Read `CLAUDE.md` first, then the spec file for the milestone.
- One milestone = one tracking issue, split into PR-sized tasks. Each PR references the spec section it implements.
- When the spec and the code disagree, **stop and update the spec first** (or ask). The spec is the source of truth.
- Use synthetic data only. Never paste production data into a prompt.
