# 02 — Domain Model

All primary keys are UUIDv7 (`binary_id`). All timestamps are `utc_datetime_usec`. `*_i18n` columns are `jsonb` maps such as `{"pt-PT": "...", "en": "..."}`.

## 1. Overview

```mermaid
erDiagram
  ORGANIZATION ||--o{ CLINIC : owns
  USER ||--o{ MEMBERSHIP : has
  CLINIC ||--o{ MEMBERSHIP : grants
  ORGANIZATION ||--o{ MEMBERSHIP : "org-level (org_admin)"
  USER ||--o| PATIENT : "claims (patient profile)"
  USER ||--o| DOCTOR : "doctor profile"
  PATIENT ||--o{ CLINIC_PATIENT : "linked at"
  CLINIC ||--o{ CLINIC_PATIENT : registers
  CLINIC_PATIENT ||--o{ VISIT : has
  DOCTOR ||--o{ VISIT : "responsible for"
  VISIT ||--o{ TREATMENT_ITEM : contains
  VISIT ||--o{ VISIT_NOTE : has
  VISIT ||--o{ PHOTO : has
  VISIT ||--o{ SIGNOFF : "signed by"
  TREATMENT_ITEM }o--o| PROCEDURE_TYPE : "is a (or free text)"
  TREATMENT_ITEM }o--o| PRODUCT : uses
  TREATMENT_ITEM }o--o| BODY_AREA : "applied to (or free text)"
  TREATMENT_ITEM }o--o| TECHNIQUE : "with"
  CLINIC ||--o{ LEDGER_EVENT : "chain per clinic"
  CLINIC_PATIENT ||--o{ ACCESS_EVENT : "accessed"
```

## 2. Tenancy and identity

### organizations
| Field | Type | Notes |
|---|---|---|
| name | string | |
| legal_name | string | |
| nif | string, encrypted | Company tax number |
| status | enum `active, suspended` | |

### clinics
| Field | Type | Notes |
|---|---|---|
| organization_id | fk | |
| name, address, city, postal_code | string | |
| ers_registration | string, nullable | ERS registration number |
| clinical_director_doctor_id | fk doctors, nullable | Diretor clínico, who attests imported records |
| default_locale | enum `pt-PT, en` | |
| timezone | string | default `Europe/Lisbon` |
| status | enum | |

### users (from `phx.gen.auth`, extended)
| Field | Type | Notes |
|---|---|---|
| email | citext, unique | |
| hashed_password | string, nullable | null = magic-link only |
| confirmed_at | datetime | |
| locale | enum | |
| platform_admin | boolean | default false |
| status | enum `active, disabled` | |

### user_devices
`user_id`, `device_hash` (hash of user agent + a long-lived signed cookie ID), `first_seen_at`, `last_seen_at`. A sign-in from an unknown device triggers an email alert (spec 03 §1). Two-factor fields (`totp_secret`, recovery codes) are added later, only if two-factor login is enabled.

### memberships
One row per (user, clinic, role). A user can hold several.

| Field | Type | Notes |
|---|---|---|
| user_id | fk | |
| organization_id | fk | always set |
| clinic_id | fk, nullable | null only for `org_admin` |
| role | enum `doctor, receptionist, manager, org_admin` | |
| active_from | date | |
| active_until | date, nullable | set when the membership ends → access stops |
| ended_by_user_id, end_reason | | |

Constraints:
- Unique `(user_id, clinic_id, role)` among active rows.
- `role = doctor` requires a verified `doctors` row for that user.

Memberships are updatable (only `active_until` and the end fields), and every change writes an `audit_event`.

### doctors
| Field | Type | Notes |
|---|---|---|
| user_id | fk, unique | |
| full_name | string | as registered |
| cedula_number | string, unique | Ordem dos Médicos professional licence number (cédula profissional) |
| specialty | string, nullable | |
| verified_at, verified_by_user_id | | set by the platform admin |

### invitations
| Field | Type | Notes |
|---|---|---|
| clinic_id | fk | |
| email | citext | |
| kind | enum `patient, doctor, receptionist, manager` | |
| clinic_patient_id | fk, nullable | for patient invites |
| token_hash | binary | single use, 7-day expiry |
| invited_by_user_id | fk | |
| accepted_at, accepted_by_user_id | | |

## 3. Patients

Two-level model (ADR-10):

- **`patients`** is the person, owned by the user once claimed. It never holds clinic data.
- **`clinic_patients`** is that person *as registered at one clinic*. It holds the clinic's demographic copy. Every clinical record points here.

### patients
| Field | Type | Notes |
|---|---|---|
| user_id | fk, unique, nullable | null until the invite is accepted |
| preferred_name | string | |
| birth_date | date | |
| contact_email, contact_phone | string | patient-maintained |
| merged_into_id | fk patients, nullable | set when the placeholder merges into an existing patient |
| access_digest | enum `weekly, immediate` | default `weekly`; it can't be turned off (spec 08 §3) |
| access_digest_sent_until | datetime | high-water mark for the digest job |

### clinic_patients
| Field | Type | Notes |
|---|---|---|
| clinic_id | fk | |
| patient_id | fk | |
| clinic_ref | string | clinic's human reference, e.g. `P-000123`; unique per clinic |
| full_name | string | |
| birth_date | date | |
| sex | enum `female, male, other, undisclosed` | |
| email, phone, address | string | |
| nif | string, encrypted, nullable | only if the clinic needs it for invoicing |
| status | enum `active, archived` | |

**Linking flow (no cross-clinic lookup):**
1. The receptionist creates a `clinic_patient` and a placeholder `patient` with `user_id = null`, then sends an invite.
2. The invitee opens the link:
   - **No account:** they register; the placeholder `patient` is claimed (`user_id` set).
   - **Has an account with a `patient`:** after login, the new `clinic_patient.patient_id` is repointed to the existing patient, and the placeholder gets `merged_into_id`. All of this happens in one transaction and writes an `audit_event`.
3. The clinic sees only "invite accepted". It never learns about other links.

**Contact updates:** when a patient edits `contact_email` or `contact_phone`, an Oban job copies the change to every linked `clinic_patients` row (GDPR right to rectification) and writes an audit event.

### consents
Insert-only.

| Field | Type | Notes |
|---|---|---|
| patient_id | fk | |
| clinic_id | fk, nullable | null = platform-level (privacy notice) |
| kind | enum `privacy_notice, cross_clinic_linking, photo_clinical, photo_marketing, terms` | `cross_clinic_linking` = explicit consent to combine clinics in one timeline (spec 08 §1) |
| document_version | string | |
| decision | enum `granted, withdrawn, acknowledged` | |
| recorded_at | datetime | |
| recorded_by_user_id | fk | patient or staff (on paper, uploaded later) |

The current consent is the latest row per `(patient_id, clinic_id, kind)`.

## 4. Catalog

Three scopes: `global` (curated by the platform), `organization` (custom additions), and free text on the item itself.

### procedure_types
`code`, `name_i18n`, `category` (`neuromodulator, filler, biostimulator, skin_booster, peel, laser_energy, thread, mesotherapy, other`), `scope`, `organization_id` (nullable), `active`.

### products
| Field | Notes |
|---|---|
| manufacturer, brand, name | e.g. Allergan / Juvéderm / Volbella |
| category | as above |
| regulatory_class | `medicine`, `medical_device`, `annex_xvi_device`, `cosmetic`, `other` |
| implantable | boolean (true for HA fillers and threads) |
| requires_batch | boolean (true for all injectables) |
| default_unit | `U`, `ml`, `mg`, `syringe`, `vial`, `thread`, `session`, `area` |
| udi_di | nullable |
| scope, organization_id, active | |

### body_areas
A hierarchy: `parent_id`, `code`, `name_i18n`, `supports_laterality` (bool), `region` (`face, neck, body`).

Seed (face): forehead, glabella, crow's feet, temples, brow, tear trough, cheek/zygoma, midface, nose, nasolabial fold, marionette lines, lips (upper, lower, vermilion border, philtrum), perioral lines, chin, jawline, masseter.
Seed (neck/body): platysmal bands, neck, décolletage, hands, axillae, abdomen, flanks, thighs, buttocks, arms.

### techniques
`code`, `name_i18n`, `applies_to_categories` (array).
Seed: bolus, linear threading (retrograde/anterograde), fanning, cross-hatching, micro-droplet, cannula, needle, plus depth levels (intradermal, subcutaneous, supraperiosteal, intramuscular).

**Clean-up:** items that use free text are listed in a manager queue. Mapping an entry to a catalogue item **creates an amendment** (ledger rule), not an update.

## 5. Clinical record (ledger)

### Ledger rules
1. Tables `visits`, `treatment_items`, `visit_notes`, `photos` (metadata), `signoffs`, `amendments`, `consents`, `access_events`, `audit_events` and `ledger_events` are **insert-only**. A trigger raises an error on `UPDATE`/`DELETE` (`asthetix_forbid_mutation()`). The retention purge in spec 05 is the only exception: a privileged DB role that the app never uses.
2. A **correction** inserts a new row with `supersedes_id = <old id>` and an `amendments` row (reason required). A **void** inserts an `amendments` row with `kind = void` and no replacement.
3. "Current" rows are rows that aren't superseded or voided. Each table gets a SQL view `current_<table>`.
4. Every clinical insert also appends a `ledger_events` row in the same transaction (§6).

### visits
| Field | Type | Notes |
|---|---|---|
| clinic_id | fk | |
| clinic_patient_id | fk | |
| responsible_doctor_id | fk doctors | grants the care relationship (spec 03) |
| occurred_at | datetime | |
| kind | enum `consultation, treatment, follow_up, review` | a visit may have 0 items |
| created_by_user_id | fk | |
| origin | enum `doctor, staff_draft, import` | |
| import_ref | string, nullable | original record ID |
| supersedes_id | fk visits, nullable | |

**Derived status:** `draft` (no signoff) → `signed` (a signoff by the responsible doctor exists), or `void`. For `origin = doctor` by the responsible doctor, the signoff is inserted in the same transaction. For `origin = import`, a bulk attestation is needed (spec 04 §7).

### treatment_items
| Field | Type | Notes |
|---|---|---|
| visit_id | fk | |
| procedure_type_id | fk, nullable | |
| procedure_free_text | string, nullable | one of the two is required |
| product_id | fk, nullable | |
| product_free_text | string, nullable | |
| batch_number | string, nullable | **required when `product.requires_batch` or the procedure category is injectable** |
| batch_expiry | date, nullable | warn if before `visit.occurred_at` |
| udi | string, nullable | full UDI if scanned |
| quantity | decimal | |
| unit | enum (as `default_unit`) | |
| body_area_id | fk, nullable | |
| body_area_free_text | string, nullable | |
| laterality | enum `left, right, bilateral, midline, na` | |
| technique_id | fk, nullable | |
| technique_free_text | string, nullable | |
| implant_card_given | boolean, nullable | required (true/false) when `product.implantable` |
| needs_normalization | boolean | generated: any `*_free_text` is set |
| supersedes_id | fk, nullable | |

Note: toxin units can't be compared across brands. Reports always group units **by product**, never as a raw total.

### visit_notes
`visit_id`, `visibility` (`patient`, `internal`), `body` (text), `author_user_id`, `supersedes_id`.

### photos
`visit_id`, `clinic_patient_id`, `body_area_id`, `kind` (`before, during, after`), `storage_key`, `thumb_key`, `content_type`, `bytes`, `sha256`, `taken_at`, `patient_visible` (default true), `uploaded_by_user_id`.
- Stored in a private bucket. Served only through signed URLs that expire in 5 minutes, issued after a policy check and an access log entry.
- EXIF/GPS is stripped server-side before storage.

### signoffs
`clinic_id`, `visit_id`, `doctor_id`, `signed_at`, `kind` (`sign`, `attest_import`), `snapshot` (jsonb), `content_hash`.

- A signoff covers the visit **and its current items, notes and photo references at that moment**. `snapshot` stores the patient-visible content (internal notes excluded), and `content_hash` is the hash of the full content.
- **The patient timeline is rendered from the latest signoff snapshot of each visit.** An amendment after signing needs a new signoff before patients see it. Until then, they keep seeing the last signed version. Clinic and doctor views read the live `current_*` views and show an "amended, awaiting signature" badge.

### amendments
`target_table`, `target_id`, `replacement_id` (nullable), `kind` (`correct`, `void`, `normalize`), `reason` (text, required), `author_user_id`, `at`.

## 6. Ledger chain

### ledger_events
| Field | Notes |
|---|---|
| clinic_id | chain is per clinic |
| seq | bigint, gapless per clinic |
| entity_table, entity_id | |
| action | `insert` |
| payload_hash | SHA-256 of the canonical JSON of the inserted row (sorted keys, no volatile fields) |
| prev_hash | `hash` of the previous event in this clinic |
| hash | SHA-256(prev_hash ‖ seq ‖ entity_table ‖ entity_id ‖ payload_hash ‖ inserted_at) |
| actor_user_id, inserted_at | |

- Appending: inside the clinical transaction, take `pg_advisory_xact_lock(hash(clinic_id))`, read the last `(seq, hash)`, then insert. Writes are serialized per clinic, which is fine at clinic scale.
- **Verifier** (Oban, nightly): recomputes the chain and every `payload_hash` against current rows, and alerts the platform admin if anything doesn't match.
- Payloads aren't stored in the chain, only hashes. A retention purge deletes the row but keeps the hash, and records a `purge` audit event. The verifier treats purged rows as expected gaps.

## 7. Audit

### access_events (reads) — patient-visible
| Field | Notes |
|---|---|
| at | |
| actor_user_id, actor_role, actor_display_name | display name is copied at the time of access |
| clinic_id | |
| patient_id, clinic_patient_id | patient_id lets the patient see accesses across clinics |
| action | `view_record, view_photo, search_result, export, agent_tool` |
| resource_table, resource_id | |
| channel | `ui, export, agent, import` |
| request_id, ip_hash | |

For search results, one event is logged per patient appearing in a result page (`search_result`), so a patient can see that they showed up in a search.

### audit_events (writes and admin actions)
`at`, `actor_user_id`, `action` (e.g. `membership.end`, `patient.link`, `doctor.verify`, `export.csv`, `login.success`, `login.failure`, `login.new_device`), `clinic_id` (nullable: null for platform-level events such as logins), `subject_table`, `subject_id`, `metadata` (jsonb, no clinical payload; enforced in code), `request_id`, `ip_hash`.

RLS on `audit_events` uses `append: :anywhere` (spec 03 §6): **any session may insert** (an audit entry must never be lost because the actor had no scope yet, e.g. a failed login), but **reads stay limited to the clinics in scope**. Platform-level rows (no clinic) are read only through a dedicated platform-admin path (M1).

## 8. Retention policies

`retention_policies`: `organization_id`, `record_class` (`clinical, photos, access_logs, audit, admin`), `trigger` (`last_visit, account_closed`), `period_months`, `action` (`flag_for_review, anonymize, delete`). The MVP only **flags** (spec 05 §4). Nothing is deleted automatically.

## 9. Indexes (initial)

- `visits (clinic_id, occurred_at desc)`, `visits (clinic_id, responsible_doctor_id, occurred_at)`, `visits (clinic_patient_id, occurred_at)`
- `treatment_items (visit_id)`, `treatment_items (product_id)`, `treatment_items (lower(batch_number))`, `treatment_items (body_area_id)`, `treatment_items (procedure_type_id)`
- `clinic_patients (clinic_id, clinic_ref)` unique; trigram index on `clinic_patients.full_name`
- `access_events (patient_id, at desc)`, `access_events (clinic_id, at desc)`
- `ledger_events (clinic_id, seq)` unique
- `memberships (user_id) where active_until is null`

Denormalize `clinic_id` onto `treatment_items`, `visit_notes`, `photos` and `signoffs`, so RLS policies are simple equality checks.
