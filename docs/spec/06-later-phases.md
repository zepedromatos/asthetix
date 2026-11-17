# 06 — Later Phases (2a–4)

Design notes so Phase 1 doesn't block later work. The phase order, dependencies and entry/exit criteria are in **spec 07 §1**. Sections here follow that order.

| Phase | Section |
|---|---|
| 2a — Notifications | §1 |
| 2b — Booking | §2 |
| 2c — Forms | §3 |
| 2d — AI assistant (read-only) | §4 |
| 3 — Second clinic and commercial readiness | §5 |
| 4 — Expansion | §6 |

## 1. Notifications (Phase 2a)

- `notifications` table + Oban workers + channel adapters (email via Brevo first; SMS in Phase 4, using an EU provider).
- Templates in pt-PT and en (Gettext + HEEx email templates).
- The access digest (art. 29(6)) is already in Phase 1 (spec 04 AC-2.4). Phase 2a moves it onto this generic framework.
- Events in 2a: new signed record available, post-treatment follow-up (per-procedure template, e.g. toxin review at 2 weeks). Appointment events arrive with 2b and form events with 2c, using the same framework.
- Per-patient preferences (`notification_preferences`); marketing is separate and needs consent.
- **No health details in email bodies.** Emails link to the app; the content sits behind login.

## 2. Booking and calendar (Phase 2b)

New aggregate `scheduling`:
- `appointments` (clinic_id, clinic_patient_id, doctor_id, starts_at, ends_at, kind, room/resource, status `requested|confirmed|checked_in|no_show|cancelled`, source `staff|patient|assistant`).
- `availability_rules` (doctor × clinic × weekday × time range) and `availability_exceptions`.
- At **check-in**, the appointment creates the visit (`appointment_id` added to visits as a nullable FK). A confirmed appointment also creates the **care relationship** (spec 03 §3), so a doctor can prepare before the first visit.
- Reminders (24 h) and confirmations go through the 2a framework.
- Calendar sync: a per-doctor iCal feed (signed URL, no patient names, just "Appointment – Clinic X"). Two-way Google/Outlook sync is Phase 4.
- Patient self-booking: optional per clinic.

Phase 1 preparation: `visits.kind`, `responsible_doctor_id` and the care rule already fit this. Nothing else is needed now.

## 3. Legal and compliance forms (Phase 2c)

- `form_templates` (org-scoped, versioned, pt-PT and en, linked to procedure categories): informed consent, medical questionnaire, photo consent.
- `form_submissions` (insert-only): template version, answers (jsonb), signed_at, signature method, IP hash, linked visit or appointment.
- Sent automatically when an appointment for a matching procedure is confirmed (needs 2b); the doctor sees whether it's complete before the visit.
- Signature: simple electronic signature (authenticated user + explicit confirmation + audit). ⚖️ The legal re-check at 2c entry decides whether informed consent for these procedures needs a qualified signature (e.g. Chave Móvel Digital).

## 4. AI assistant (Phase 2d read-only; actions in Phase 4)

### Goal
Users ask questions in natural language instead of navigating, for example:
- Patient: "When did I last have botox and which batch was it?", "What was injected in my lips?"
- Doctor: "Which of my patients at Lumière had Profhilo in the last 6 months?"
- Manager: "How many syringes of Volbella did we use in October, by doctor?"

### Architecture
```
LiveView chat ──> Asthetix.Assistant (per-scope session)
                    ├─ builds the tool list for scope.role
                    ├─ Provider adapter ──> LLM (EU endpoint)
                    └─ tool calls ──> existing context functions (scope, args)
                                        └─ Policy + RLS + access_events(channel: :agent)
```

Principles:
1. **Tools are the existing context functions.** The model never writes SQL or queries the DB directly. Each tool is a thin wrapper with a JSON schema: `Clinical.list_visits/2`, `Search.items/2`, `Reports.product_usage/2`, etc. This is why 2d only depends on M4, not on 2a–2c.
2. **Same scope, same policy.** The assistant can never see more than the user could in the UI. This is why every context takes a `%Scope{}` from day one.
3. **The tool set depends on role.** A receptionist's assistant has no clinical tools.
4. **Read-only in 2d.** Actions in Phase 4 (book an appointment, draft a visit) always produce a *draft* that a human confirms in the UI.
5. **Every tool call is logged** in `access_events` with `channel = agent`, so the patient's access log shows "Dr. X (assistant)".
6. **Answers are grounded.** The system prompt requires answering only from tool results, citing visits as deep links, and saying "not found in your records" rather than guessing. No clinical advice: point the user to their clinic (also keeps it clear of medical-device software, spec 08 §7).
7. **Prompt-injection hygiene.** Free-text fields (notes, free-text items) are wrapped and marked as data in tool output. 2d tools have no side effects, so any injection is limited to what the user can already read.
8. **Minimal persistence.** Transcripts contain health data. Store them in our DB with 30-day retention by default; the user can delete them at any time. Ask the provider for zero data retention.
9. **Transparency.** Show a clear "You're talking to an AI assistant" notice (AI Act art. 50; spec 08 §7).

Entry requirements (spec 07 §1): DPIA updated for the assistant, legal re-check, eval set built.

### Provider choice (ADR-08)
- Behaviour `Asthetix.AI.Provider` with `chat(messages, tools, opts) :: {:ok, response} | {:error, term}`, plus streaming.
- **Default: Mistral La Plateforme.** French company, EU processing by default, DPA, no training on API data, zero data retention available on request. Matches the sovereignty choice made for hosting.
- **Challenger: Claude on AWS Bedrock in an EU region**, using EU inference profiles only and never global ones. Anthropic's direct API offers no EU-only processing region today, so Bedrock (or Vertex AI in an EU region) is the route.
- **How to decide:** an eval set of about 50 questions per role, with expected tool calls and answers, run on synthetic data. Measure tool-selection accuracy, groundedness (no invented facts), refusal correctness, p95 latency and cost per answer. Pick the provider that wins on accuracy, and keep the other as a fallback through the adapter.
- Client: `Req`, or the Elixir `langchain` library if its tool-calling support for both providers is mature at 2d start.

## 5. Second clinic and commercial readiness (Phase 3)

Can start any time after Phase 1.5. Driven by commercial timing; it doesn't need 2a–2d.
- **DPO** appointed and notified to the CNPD before the second clinic (spec 08 §4).
- **Assisted clinic onboarding:** the platform admin creates the organisation, then an in-app flow covers clinic details, DPA acceptance (versioned, stored), clinic privacy notice, staff invites, and the catalogue starting set. Fully self-service sign-up is Phase 4.
- **Subscription billing:** per-organisation plan, invoices through the certified invoicing provider (§6). No card data in Asthetix.
- **Operations:** uptime monitoring and alerting (EU-based), on-call rules for one person, status page, support inbox, and an incident runbook extended to several controllers.
- **External penetration test** before the second clinic goes live.
- **EHDS scope decision** (spec 08 §6) recorded as an ADR.
- **Exit:** second clinic live with **no code changes specific to that clinic**. That proves the multi-tenancy.

## 6. Expansion (Phase 4, picked one at a time)

### Payments and invoicing
- In Portugal, invoices must be issued by **AT-certified invoicing software**. **Don't build invoicing.** Integrate with a certified provider through its API, and keep only the references (invoice id, number, status) in Asthetix.
- Medical services can be VAT-exempt, but invoices are still required. The VAT treatment is configured per clinic/organisation, not hard-coded.
- Online payments (pre-booking deposits, needs 2b): an EU payment provider with SEPA and MB WAY support.

### Other items
- **AI assistant actions:** booking and drafting visits for doctor sign-off (§4, principle 4).
- **Two-way Google/Outlook calendar sync** and **SMS** notifications.
- **Clickable body-map diagram:** an SVG whose regions map to `body_areas.code`. The catalogue hierarchy already supports it.
- **Patient-controlled sharing:** the patient grants Clinic B time-boxed read access to Clinic A snapshots → a `share_grants` table, visible in both access logs.
- **Mobile API/app:** JSON API over the same contexts (`/api/v1`, token auth), reusing `Policy`.
- **Self-service clinic sign-up:** sign-up + KYC of the clinic (ERS registration, clinical director) + automatic DPA acceptance.
