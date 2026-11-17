# 05 — Compliance (Portugal / EU)

> Engineering's reading of the rules, used to drive the design. **Not legal advice.** The detailed research behind the open items is in `08-legal-research.md`. Items marked ⚖️ are confirmed at the **pre-rollout gate** (spec 08 §9) before going live at a real clinic.

## 1. Roles

| Party | GDPR role | Consequence |
|---|---|---|
| Clinic (its organisation) | **Controller** of its patients' clinical records | Signs a data processing agreement (DPA, art. 28) with Asthetix |
| Asthetix | **Processor** for the clinics | Needs a DPA template, a list of sub-processors, and to notify breaches to the controller without undue delay |
| Asthetix | **Controller** of the patient platform account and the cross-clinic linking (spec 08 §1) | Own privacy notice for patients; explicit consent (art. 9(2)(a)) for linking; no secondary use of clinic data |

Sub-processors at MVP: Clever Cloud (hosting, DB, storage) and Brevo (email). From Phase 2d, the AI provider (spec 06 §4).

## 2. Lawful basis

- Clinical records: GDPR art. 6 (contract / legal obligation) **plus** art. 9(2)(h) (provision of health care), under professional secrecy (art. 9(3)). **Consent isn't the legal basis for the clinical record.** Consenting to a medical act is a different thing from consenting to data processing.
- Marketing use of photos or data: separate, explicit consent that can be withdrawn → `consents.kind = photo_marketing`.
- The privacy notice is acknowledged with its version → `consents.kind = privacy_notice`.

## 3. Requirements → design

| # | Source | Requirement (paraphrased) | Design response |
|---|---|---|---|
| R1 | Lei 58/2019 art. 29(1) | Access to health data follows **need to know** | Care-relationship rule; receptionist sees no clinical data; platform admin has no clinical access (spec 03) |
| R2 | CNPD Barreiro Montijo decision (2018, €400k) | Penalised: far more doctor profiles than doctors (985 vs 296), non-clinical staff with clinical access, weak authentication | Membership end revokes access immediately; roles separated; strong passwords + new-device alerts (two-factor login deferred, a decision for the pre-rollout gate, spec 08 §9); quarterly **access review report** for managers (active memberships and last login) |
| R3 | Lei 58/2019 art. 29(6) | The data subject must be **notified of any access** to their data; the controller must provide the traceability and notification mechanism | Every read is logged in `access_events`; patient-facing access log **plus an access digest email** in the MVP (spec 08 §3) |
| R4 | GDPR art. 15 & 20; ERS guidance | Patients have free, direct access to their clinical information; portability | Patient timeline + self-service export (JSON + printable) |
| R5 | GDPR art. 16 | Rectification | Patients edit contact details; clinical corrections go through amendments (history kept) |
| R6 | GDPR art. 5(1)(e); Lei 58/2019 art. 21 | Keep data no longer than the legal or purpose-based period | Retention policy engine (§4) |
| R7 | MDR (EU) 2017/745 art. 18 & art. 27(9); Annex XVI covers dermal fillers | Health institutions give implanted patients an implant card and device information, and store the UDI of class III implantable devices, preferably electronically | `products.implantable`, `treatment_items.udi`, `implant_card_given`; patient "Implants" page |
| R8 | GDPR art. 32 | Security appropriate to the risk | §5 |
| R9 | GDPR art. 35 | DPIA for high-risk processing (health data, new technology, multiple controllers) | **Do the DPIA before the pilot goes live** (gate G4; spec 08 §5) |
| R10 | GDPR art. 37 / Lei 58/2019 | DPO where core activities involve large-scale processing of health data | ⚖️ A single clinic probably doesn't qualify. Asthetix as a multi-clinic processor probably will once commercialised → appoint an external DPO before the second clinic |
| R11 | GDPR art. 33–34 | Breach notification (controller → CNPD within 72 h) | Processor → clinic notification runbook; audit trail supports the investigation |
| R12 | EHDS Regulation (EU) 2025/327 | Applies generally from 26 Mar 2027. EHR systems must include harmonised **interoperability and logging components**, phased in from 2029 and 2031 for the priority data categories | ⚖️ Check whether Asthetix counts as an "EHR system" for any priority category. In the meantime our access logs and structured export keep that path open. Watch the implementing acts (due by Mar 2027) |

## 4. Retention

**Finding:** Portugal has no single retention period for clinical records at **private** clinics. The rules are spread across sector diplomas, mostly written for public hospitals, and private providers lack uniform guidance. In September 2025 a working group (Despacho n.º 10918/2025) was set up to define differentiated retention periods for SNS/SPMS systems. Its 12-month mandate can be extended by 6 months, and its output may become a national reference.

**Design (configurable, conservative):**
- **No automatic deletion in the MVP.**
- `retention_policies` per organisation: `record_class` (clinical, photos, access logs, audit, admin), `trigger` (last visit / account closure), `period`, `action` (`flag_for_review`, `anonymize`, `delete`).
- Proposed default ⚖️: clinical records and photos are **flagged for review 20 years after the patient's last visit at that clinic**. The reasoning: the ordinary civil limitation period is 20 years (Código Civil art. 309), which covers contractual liability claims. Access logs are kept at least as long as the records they refer to.
- Purge, once enabled, runs as a separate DB role. It deletes payload rows, keeps the ledger hashes, and writes a `purge` audit event (spec 02 §6).
- Erasure requests (art. 17) on clinical records are generally refused while the legal or defence-of-claims retention applies. The refusal is recorded. Platform-account data (login, preferences) is erased when asked.

## 5. Security measures (art. 32)

| Control | Implementation |
|---|---|
| Hosting | EU only, HDS-certified PaaS (ADR-03); no US-controlled sub-processor at MVP |
| Encryption in transit | TLS 1.2+ only, HSTS |
| Encryption at rest | Provider disk encryption + `cloak_ecto` for NIF and other high-risk identifiers |
| Authentication | Strong passwords, new-device alerts, sudo mode for sensitive actions, rate limits, session timeouts (spec 03 §1). Two-factor login deferred (spec 08 §9) |
| Authorization | One central policy module + RLS; exhaustive policy tests |
| Least privilege | Platform admin can't see clinical data; app DB role can't bypass RLS or mutate the ledger |
| Integrity | Insert-only tables + hash chain + nightly verification |
| Photos | Private bucket, 5-minute signed URLs, EXIF/GPS stripped |
| Logging | Access + audit events; no PHI in application logs (Logger metadata filter; `filter_parameters` for `name`, `email`, `phone`, `nif`, `notes`, `batch_number`) |
| Backups | Daily managed backups; **quarterly restore test**, written down |
| Dependencies | `mix_audit` + `sobelow` in CI; Renovate/Dependabot |
| Secrets | Clever Cloud env vars; no secrets in the repo |
| Staging | Synthetic data only. Production data never leaves production |

## 6. Not applicable / clarified

- **HDS certification** is a French legal requirement, not a Portuguese one. We choose an HDS host for assurance, not obligation.
- **Botulinum toxin** is a medicine, not a device. Batch recording supports pharmacovigilance reporting (Infarmed). It isn't covered by MDR implant rules.
- **EU AI Act** (Phase 2d assistant): art. 50 transparency has applied since 2 Aug 2026 (spec 08 §7). The assistant must disclose that it's an AI and stay retrieval-only, so it isn't medical device software.

## Sources

- Lei n.º 58/2019, art. 29 (health and genetic data). Text quoted in Ordem dos Médicos (Sul) FAQ: https://www.omsul.pt/Portals/0/docs/ACESSO-A-INFORMACAO-2.pdf
- Legiscope, "RGPD na saúde: clínicas e hospitais": https://www.legiscope.com/blog/rgpd-saude-clinicas-hospitais.html
- Cuatrecasas, "Conservação de dados de saúde: rumo a novas regras" (Despacho 10918/2025): https://www.cuatrecasas.com/pt/spain/farmaceutico-saude/art/conservacao-de-dados-de-saude-rumo-novas-regras
- CNPD Barreiro Montijo decision: IAPP https://iapp.org/news/a/first-gdpr-fine-in-portugal-issued-against-hospital-for-three-violations ; Garrigues https://www.garrigues.com/es_ES/garrigues-digital/primeras-sanciones-en-aplicacion-del-rgpd-en-portugal
- ERS on patients' right of access: https://24noticias.sapo.pt/atualidade/artigos/ha-hospitais-a-dificultar-acesso-de-utentes-aos-seus-dados-pessoais-de-saude-so-este-ano-a-ers-recebeu-1-241-queixas
- MDR Annex XVI / implant card / UDI storage: MHRA guidance https://assets.publishing.service.gov.uk/government/uploads/system/uploads/attachment_data/file/748131/Guidance_leaflet_on_Annex_XVI_products_.pdf ; BASG https://basg.gv.at/en/healthcare-professionals/medical-device-operators
- EHDS: European Commission https://health.ec.europa.eu/ehealth-digital-health-and-care/certification-ehr-systems_en ; A&O Shearman https://www.aoshearman.com/en/insights/ao-shearman-on-life-sciences/european-health-data-space-regulation-sets-requirements-for-electronic-health-record-systems
