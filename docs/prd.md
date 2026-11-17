# Asthetix — Product Requirements Document

| Field | Value |
|---|---|
| Product | Asthetix (working name) |
| Version | 2.0 (supersedes the March 2026 v1, started over) |
| Date | 2026-11-17 |
| Owner | Zé Pedro |
| Status | Draft for review |
| Companion | Technical spec in `docs/spec/` |

---

## 1. Problem

Aesthetic-medicine clinics record procedures on paper, in spreadsheets or in generic clinic software. This causes three problems:

1. **Patients have no view of their own history.** They don't know which product went where, from which batch, or who injected it. That matters for safety, for follow-up at another clinic, and for product recalls.
2. **Clinics can't answer traceability questions quickly.** "Which patients got batch X?", "What did Dr. Y inject last quarter?", "How much of product Z did we use on lips?"
3. **Doctors work across several clinics.** They have no single view of the patients they treat. When they leave a clinic, there's no clean rule for what they keep.

## 2. Vision

One platform where every aesthetic procedure is recorded once, structured and traceable to the batch, and where each party sees exactly what they need:

- the **patient** sees their whole history across clinics;
- the **doctor** sees the patients they care for at the clinics they currently work for;
- the **clinic** sees and searches everything that happened at that clinic.

Later, the same record supports booking, notifications, compliance paperwork, and an AI assistant that answers questions instead of making users navigate forms.

## 3. Context and constraints

- **First deployment:** one clinic in Lisbon (the pilot), during 2027. After that, SaaS for other clinics.
- **Team:** one engineer working with Claude Code. Speed and low operational overhead are hard constraints.
- **Markets:** Portugal first, then the wider EU. Languages: Portuguese (pt-PT) and English.
- **Regulation:** health data is special-category data under GDPR art. 9. Portuguese Lei 58/2019 adds rules for health data. EU-hosted infrastructure is a must. See `docs/spec/05-compliance.md`.
- **Multi-tenancy:** patients visit several clinics and doctors work at several clinics. Clinics belonging to different legal entities must be strictly separated, for privacy and for competitive reasons.

## 4. Users and roles

| Role | Who | Scope |
|---|---|---|
| **Patient** | Person receiving treatments | Own data, across every clinic they're linked to |
| **Doctor** | Physician registered with Ordem dos Médicos | Patients they have a care relationship with, at clinics where they're currently active |
| **Receptionist** | Front-desk staff | One clinic. Administrative data only, no clinical detail |
| **Clinic manager** | Clinic administrator | One clinic. Everything in that clinic |
| **Organisation admin** | Owner of a group of clinics (one legal entity) | Every clinic in their organisation |
| **Platform admin** | Asthetix operator | Creates organisations and clinics, verifies doctors. **No access to clinical data** |

One person can hold several roles. A doctor can also be a patient, and a manager can also be a doctor. Each role is a separate membership, and the user switches context explicitly.

## 5. Scope and phases

### 5.1 In scope (Phase 1)

**Accounts and access**
- Email login. Patients use a magic link or a password. Doctors and staff use a password, with a magic link as a fallback. **Two-factor login is not in the MVP.** It's a decision to revisit at the pre-rollout gate (spec 08 §9). Compensating controls: strong passwords, email alerts on sign-in from a new device, rate limiting, short sessions, and re-authentication before sensitive actions (exports, ending memberships, attestation).
- Invitations: a clinic invites patients, doctors and staff by email.
- A patient who already has an account elsewhere links the new clinic to it. The inviting clinic never learns that the patient exists at another clinic.
- The platform admin creates organisations and clinics, and verifies each doctor's cédula profissional.

**Clinical record (ledger)**
- A **visit** has a clinic, a patient, a responsible doctor, a date and a type (consultation, treatment, follow-up, review). A visit can have **no procedures**, e.g. a consultation only.
- A visit has zero or more **treatment items**. Each item records: procedure, product, batch number, batch expiry, quantity and unit, body area (with side), technique, and optionally the device's UDI.
- Procedures, products, body areas and techniques come from catalogues, with free text as a fallback. Free-text entries are flagged for later clean-up.
- **Batch number is mandatory** for any product marked as requiring one, which includes all injectables.
- Each visit has two notes: one the patient can see, and one internal.
- **Photos** (before, during, after), linked to the visit and body area. Patients see their own photos.
- **The record is a ledger.** Nothing is overwritten or deleted. A correction is a new amendment with a mandatory reason, and the original stays visible in the history. Every entry is chained by hashes, so tampering can be detected.
- **Approval workflow.** Records drafted by a clinic manager stay pending until the responsible doctor signs them. Records created by the doctor are signed on creation. Patients only see signed records.
- **Implant information.** For implantable devices, such as hyaluronic-acid fillers, the record keeps the device identification the patient needs. The doctor confirms that the physical implant card was handed over.

**Patient view**
- A timeline of every signed visit across all linked clinics. For each one: where, when, who, procedures, products, batches, areas, techniques, quantities, patient-visible notes and photos.
- A printable implant-information page.
- A **"Who accessed my record"** log, plus an **access digest email** (weekly by default, or immediately; no health details or clinic name in the email). Lei 58/2019 art. 29(6) requires patients to be notified of any access (spec 08 §3).
- Editing their own contact details, which flow through to the clinics they're linked to.
- Exporting their data as JSON plus a printable report (right of access and portability).
- Recording consent and acknowledgement of the privacy notice, with versions.
- **Explicit consent before combining clinics** in one timeline. Asthetix is the controller of the cross-clinic linking (spec 08 §1). If the patient withdraws it, each clinic's records are shown separately.

**Doctor view**
- A list of patients they have a visit with (any status) at clinics where they're currently active.
- The full history of each of those patients at that clinic, because clinical safety needs prior treatments by other doctors.
- Creating visits and items, signing drafts, amending with a reason.
- A queue of records waiting for their signature.
- A **professional log** that survives leaving a clinic. It lists the procedures they personally performed: date, clinic, procedure, area, product and batch. The patient is identified only by the clinic's reference code and initials, and nothing else of the patient's record is included.
- A simple dashboard: activity over time, mix of procedures, pending sign-offs.

**Clinic views**
- *Receptionist:* create and edit patient administrative data, send invites, see the list of visits (date, doctor, type) with no clinical detail.
- *Manager:* everything a receptionist can do, plus manage doctors and staff (invite, end membership), draft clinical records, and full search and dashboards.
- **Search**, with filters that can be combined: patient, doctor, procedure, product, batch, body area, date range, signature status. Results can be grouped by patient, doctor, product or area.
- **Batch recall lookup:** given a batch number, list every patient and visit that used it.
- CSV export of search results. Every export is logged.
- A simple **dashboard**: visits over time, top procedures, product use by product and batch, activity per doctor, pending sign-offs, entries waiting for catalogue clean-up.
- Ending a doctor's membership revokes that doctor's access immediately.

**Platform**
- Portuguese (pt-PT) and English user interface.
- Access and audit logs for every read and write of clinical data.
- A data importer for the pilot clinic's existing records. It's a one-off developer tool, not a feature in the product UI (§8).

### 5.2 Phases after the MVP

The MVP is **Phase 1**. Later phases are listed below. Order, dependencies, entry/exit criteria and sizes are in `docs/spec/07-delivery-plan.md` §1, and design notes in `docs/spec/06-later-phases.md`.

| Phase | Contents |
|---|---|
| 1.5 — Pilot stabilisation | Fixes and pilot feedback; resolve Q1, Q2, Q5 |
| 2a — Notifications | Generic notifications (new record available, post-treatment follow-ups). The access digest is already in Phase 1 |
| 2b — Booking | Own calendar, availability, reminders, per-doctor iCal feed; check-in creates the visit |
| 2c — Forms | Informed-consent and questionnaire templates sent before a visit, simple e-signature |
| 2d — AI assistant (read-only) | Questions in natural language for every role, with the same permissions as the UI. Can run in parallel with 2a–2c |
| 3 — Second clinic and commercial readiness | DPO, assisted clinic onboarding with DPA acceptance, subscription billing, monitoring, pen test, EHDS decision |
| 4 — Expansion (by demand) | Payments and invoicing, AI assistant actions, two-way calendar sync, SMS, body-map diagram, patient-controlled sharing, mobile app, self-service clinic sign-up |

## 6. Key user stories (MVP)

**Patient**
- P1. As a patient, I accept a clinic's invite and see my treatments without filling in any forms.
- P2. As a patient treated at two clinics, I see one timeline that covers both.
- P3. As a patient, I can find which product and batch was injected into my lips last March.
- P4. As a patient, I can see every time someone opened my record, who it was and when.
- P5. As a patient, I can download all my data.

**Doctor**
- D1. As a doctor, I record a treatment in under two minutes, choosing from catalogues. If a product doesn't fall under the batch rule, I can save it without a batch number.
- D2. As a doctor, I review and sign records that the manager drafted for me.
- D3. As a doctor working at two clinics, I see my patients per clinic, with clinics kept clearly separate.
- D4. As a doctor who left a clinic, I still see my own professional log, but no longer see those patients' records.
- D5. As a doctor, I correct a mistake by amending, and the patient sees the corrected version.

**Clinic**
- C1. As a receptionist, I register a new patient and send an invite.
- C2. As a manager, I invite a doctor. They join once their cédula has been verified.
- C3. As a manager, after a manufacturer recall, I list every patient treated with batch X in under 10 seconds.
- C4. As a manager, I see which doctor did which procedures, with which products, over a period.
- C5. As a manager, I end a doctor's membership and their access stops immediately.
- C6. As a manager, I see how much of each product we used this month.

## 7. Success metrics (pilot)

| Metric | Target |
|---|---|
| Treatments recorded in Asthetix rather than in the legacy system | 100% from go-live + 2 weeks |
| Median time for a doctor to record a treatment visit | ≤ 2 min |
| Patients who activate their account after an invite | ≥ 50% within 3 months |
| Time to answer "which patients got batch X?" | < 10 s, no developer help |
| Free-text catalogue entries | < 10% of items after 1 month |
| Cross-tenant data leaks | 0, verified by automated policy tests |

## 8. Data migration (pilot)

The pilot clinic's existing records are imported once:

1. Look at the structure of the existing data using column headers and **synthetic or anonymised samples only**. No real patient data goes to an AI model.
2. Generate an import script with AI help (Claude Code) and review it.
3. Do a dry run into staging, then reconcile the counts with the clinic.
4. Run it against production. Imported entries are labelled as **imported**, keep a reference to the original record, and are confirmed in bulk by the clinic's diretor clínico before patients can see them.

## 9. Non-functional requirements

| Area | Requirement |
|---|---|
| Hosting | EU only. A provider with no US parent company, certified for health data (see spec 01) |
| Security | Encryption in transit and at rest. Strong passwords + new-device sign-in alerts (two-factor login deferred, see spec 08 §9). Re-authentication before sensitive actions. Database-level tenant isolation as a second line of defence |
| Audit | Every read and write of clinical data is logged with who, what, when and the context (UI, export, AI assistant) |
| Integrity | Clinical tables are insert-only and checked by a hash chain on a schedule |
| Availability | 99.5% during pilot business hours. Daily backups, with a restore tested before go-live |
| Performance | Pages under 500 ms at p95. Clinic searches under 2 s on 100k items |
| Accessibility | WCAG 2.1 AA for patient-facing screens |
| Devices | Responsive web: desktop for clinics, mobile and desktop for patients and doctors |
| i18n | pt-PT and en from day one. No hard-coded user-facing strings |

## 10. Open questions

| # | Question | Owner | Blocks |
|---|---|---|---|
| Q1 | Can receptionists also draft clinical records, or only managers? (Assumed: only managers.) | Zé Pedro / pilot clinic | M2 |
| Q2 | Should staff at different clinics of the same organisation see each other's patients? (Assumed: no, only organisation admins see every clinic.) | Zé Pedro | M1 |
| Q3 | Controller and processor roles. **Researched (spec 08 §1):** clinic = controller of clinical records; Asthetix = processor for those and controller of the patient account and the cross-clinic linking (explicit consent). Confirm at the gate | Zé Pedro → lawyer/DPO at gate G3 | Pilot go-live |
| Q4 | Retention period. **Researched (spec 08 §2):** no fixed period for private clinics' clinical records; contractual liability runs 20 years. Default: flag for review 20 years after the last visit; no automatic deletion. Re-check at gate G1 | Zé Pedro → gate G1/G3 | M5 |
| Q5 | Do nurses or aesthetic practitioners need a role of their own? | Pilot clinic | Phase 1.5 |
| Q6 | Is the in-app access log enough for art. 29(6)? **Researched (spec 08 §3):** "notified" suggests push. Access digest email added to the MVP. Confirm at the gate | Zé Pedro → gate G3 | M3 |
| Q7 | Two-factor login. **Deferred from the MVP** (product decision, 2026-11-17). Re-decided at gate G2 before going live at a real clinic | Zé Pedro | M5 |
