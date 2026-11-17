# 08 — Legal Research Memo

> Engineering research done to unblock design decisions. **Not legal advice.** Every finding here is re-checked at the pre-rollout gate (§9) before Asthetix goes live at a real clinic.

| | |
|---|---|
| Researched | 2026-11-17 |
| Method | Primary texts where reachable (Diário da República, GDPR, EDPB, Commission pages), plus law-firm and regulator commentary. Analogues from comparable platforms |
| Next review | Pre-rollout gate (§9), then yearly and before each new phase |

## Summary

| # | Question | Finding | Decision for MVP | Confidence |
|---|---|---|---|---|
| Q3 | Who is controller of what? | Mixed roles, the same model Doctolib uses. Clinic = controller of clinical records; Asthetix = processor for those and **controller of the patient platform account and the cross-clinic linking** | Two privacy notices; **explicit consent for cross-clinic linking**; Asthetix never uses clinic data for its own purposes | Medium–high |
| Q4 | Retention period | No fixed period for clinical records at private medical clinics. Contractual medical liability has a **20-year** limitation period | Flag for review 20 years after the last visit; no automatic deletion | Medium |
| Q6 | Is an in-app access log enough for art. 29(6)? | The law says the patient "must be notified" of any access. A log the patient has to go and look at may not count as notification. The implementing portaria seems never to have been published | **Add a push notification:** an email digest of accesses, in the MVP | Medium |
| — | DPO | Not likely mandatory for one clinic. Likely mandatory for Asthetix once it serves several clinics (processors are covered too) | Appoint before the 2nd clinic | Medium |
| — | DPIA | The duty sits with the clinic (controller); Asthetix helps. Health data + new technology → strongly indicated; certain once the AI assistant ships | Do it before the pilot goes live | High (prudent) / Medium (strictly mandatory) |
| — | EHDS | Plausibly an "EHR system" (procedures and medication are patient-summary data). Manufacturer obligations start in 2029 | No MVP impact; decide before commercial expansion | Low |
| — | AI Act (Phase 2d) | Art. 50 transparency has applied since 2 Aug 2026 and was not delayed | The assistant must say it's an AI; keep it to retrieving records, so it doesn't count as a medical device | High |
| — | Two-factor login | Not explicitly required by Portuguese law today. A portaria foreseen in art. 29(7)(b) would set authentication requirements | Deferred; compensating controls in place; re-decide at the gate | Medium |

---

## 1. Q3 — Controller and processor roles

### Findings
- A party can be **controller for some operations and processor for others** on the same platform. A service provider that uses data for purposes of its own is a controller for that processing, not a processor (EDPB Guidelines 07/2020).
- **Closest analogue: Doctolib** (an EU health-booking platform with patient accounts used across many practitioners). Doctolib says it is the **controller** of data collected to create and manage the patient's user account, and a **processor** for data collected in consultations and patient follow-up, which the health professionals control.

### Applied to Asthetix

| Processing | Controller | Asthetix role | Legal basis (controller's) |
|---|---|---|---|
| Clinical record: visits, items, photos, notes, signoffs | Clinic (organisation) | Processor (art. 28 DPA) | Art. 6(1)(b)/(c) + art. 9(2)(h) |
| Clinic staff and doctor accounts, memberships, audit logs | Clinic | Processor | Art. 6(1)(b)/(f) |
| Access log + access notifications (art. 29(6)) | Clinic (the duty is the controller's) | Processor (implements the mechanism) | Legal obligation (Lei 58/2019 art. 29(6)) |
| **Patient platform account:** login, contact details, devices, language | **Asthetix** | Controller | Art. 6(1)(b), contract with the patient |
| **Cross-clinic linking + combined timeline view** | **Asthetix** for the linking. Each clinic for its own records shown in the timeline | Controller (linking) / processor (each clinic's content) | Linking shows which aesthetic clinics a person is treated at; treat this as health data → **art. 9(2)(a) explicit consent** at linking time |
| Doctor's professional log after leaving a clinic | Clinic (provides it) | Processor | ⚖️ Probably art. 9(2)(f) (defence of legal claims) + data minimisation (ref + initials). Must be written into the clinic DPA |
| Platform metrics | Asthetix | Controller | Only for **anonymous aggregates** (counts of clinics and users). Any use of clinic content for its own purposes (benchmarks, AI training) is **prohibited** by the DPA |
| Data import | Clinic | Processor (on documented instructions) | — |

### Design changes
1. **Linking consent screen.** When a patient links a second clinic, or activates an account that will combine clinics, show an explicit consent, separate from the terms: "Show my records from all my clinics in one place". It's versioned and stored in `consents` (`kind = cross_clinic_linking`). It can be withdrawn: the clinics stay linked but are shown separately, one at a time, with no combined view.
2. **Two privacy notices.** (a) Asthetix → patients, for the platform account and linking. (b) A clinic → patients template, for clinical records processed in Asthetix.
3. **DPA template (clinic ↔ Asthetix)** must cover the art. 28(3) contents. It must also state: sub-processors (Clever Cloud, Brevo); EU-only processing; no secondary use; helping with DPIAs and data-subject rights; breach notice "without undue delay"; return or deletion at the end of the contract; the professional-log arrangement; anonymous platform metrics.

## 2. Q4 — Retention

### Findings
- **Clinic licensing rules don't set a number.** Portaria n.º 92/2024/1 (minimum requirements for private medical clinics and consultórios) art. 7(1) requires keeping patients' clinical records "durante o prazo legalmente estabelecido" (for the period the law sets). The **five-year minimum** in art. 7(2) applies to quality, equipment, waste and governance documents, **not** to clinical records.
- **The national effort is SNS-only and not finished.** The working group created by Despacho n.º 10918/2025 must define retention periods for health data in **SPMS-managed (public) systems**. Its 12-month mandate from 17 Sep 2025 can be extended by up to 6 months, so it ends by about March 2027 at the latest. Its output may become a national reference.
- **ERS** published a note on retention in May 2019, but itself warns that the note could raise doubts of interpretation, and refers readers to ERS or to the competent bodies.
- **Liability horizon.** Courts treat the relationship between a patient and a private clinic as contractual. Contractual liability falls under the **20-year ordinary limitation period of Código Civil art. 309.º**. Non-contractual claims (art. 498.º) have 3 years. Clinical records are the clinic's main evidence, so keeping them for 20 years is defensible under storage limitation (GDPR art. 5(1)(e); Lei 58/2019 art. 21).

### Decision
- Keep the default: **flag records for review 20 years after the patient's last visit at that clinic**. No automatic deletion. Access logs follow the records they refer to.
- Each organisation can change the policy (`retention_policies`).
- Re-check when the working group reports (§9 G1).

## 3. Q6 — Art. 29(6): notifying patients of accesses

### Findings
- Text: the data subject "deve ser notificado de qualquer acesso" (must be notified of any access) to their personal data. The controller must make available a "mecanismo de rastreabilidade e notificação" (traceability and notification mechanism).
- The CNPD's Deliberação 2019/494, which disapplied several provisions of Lei 58/2019, **does not include art. 29**. So art. 29(6) applies.
- Art. 29(7) says a portaria will set the minimum technical requirements, covering differentiated access permissions, **prior authentication requirements of whoever accesses**, and **an electronic log of accesses and the data accessed**. I found **no evidence that this portaria was ever published**.
- No CNPD or ERS guidance found on the form the notification should take.

### Interpretation
"Notified" points to the patient being informed, not just able to look things up. A pull-only log is a defensible minimum, but a notification on top costs little and removes the ambiguity.

### Decision (MVP scope change)
- Keep the in-app **"Who accessed my record"** log.
- **Add an access digest email to the MVP:**
  - Weekly by default; the patient can switch to "immediately". It can't be switched off, because it's a legal duty.
  - Counts accesses by anyone other than the patient. No health details and **no clinic name** in the email (an email inbox isn't a safe channel): "Your health record was accessed 3 times this week. See who and when in Asthetix."
  - Patients without an activated account get it at the email address the clinic has on file. With no email on file, the log is available on request through the clinic (documented in the clinic notice).
- Assistant (Phase 2d) accesses are included and labelled as such.

## 4. Data Protection Officer

- GDPR art. 37(1)(c) requires a DPO from **controllers and processors** whose core activities involve large-scale processing of special-category data. Recital 91 says that one physician's processing of their patients' data is not "large scale".
- **Pilot clinic:** probably not mandatory. Document the assessment in the DPIA.
- **Asthetix:** at one clinic, probably not. As a multi-clinic SaaS, likely yes → **appoint an external DPO before onboarding the second clinic** (Phase 3). In Portugal no certification is required. The appointment is notified to the CNPD through its online form.

## 5. DPIA

- The duty sits with the **controller (the clinic)**. Asthetix must help (art. 28(3)(f)). It's cheapest for Asthetix to write a **pre-filled DPIA template** that each clinic adopts.
- Triggers: GDPR art. 35(3)(b) (large-scale special-category data) and the CNPD list (Regulamento 1/2018), which includes special-category data processed with **new technologies**. The Phase 2d AI assistant clearly falls under this, so the DPIA must be updated then.
- **Decision:** DPIA completed and signed by the pilot clinic before go-live (gate G4).

## 6. EHDS (Regulation (EU) 2025/327)

- An "EHR system" is any software that lets you store, view, export or import data in the **priority categories**. The first of these is **patient summaries**, which include medical history, procedures and medication.
- Asthetix stores procedures and products (including medicines and implants) per patient. Plausibly in scope. Obligations fall on the **manufacturer** when the system is placed on the market: harmonised interoperability + logging components, CE self-declaration. They apply from 2029 for the first group of categories.
- **Decision:** no MVP impact. Keep structured data + access logging (both already designed). **Decide on scope in Phase 3 (before commercial expansion), at the latest during 2028**, once the implementing acts (due by March 2027) are out.

## 7. AI Act and medical-device boundary (Phase 2d)

- Art. 50 transparency obligations (telling people they're interacting with an AI) **have applied since 2 August 2026**. The Digital Omnibus delayed high-risk obligations but not these.
- If the assistant gave diagnostic or treatment advice, it could qualify as medical device software under the MDR. **Keep it retrieval-only** ("what was recorded"), refuse clinical advice, and record this design intent in the DPIA.

## 8. Other notes

- **Facial photos** become biometric data only when processed through specific technical means to identify a person (GDPR recital 51). **Never add face matching or recognition.**
- **Minors:** ⚖️ MVP patient self-accounts are for adults only. Minors' clinical records can exist, but online access for a legal representative is a later feature, to check at the gate.
- **Professional secrecy** (Lei 58/2019 art. 29(2) and (4)) applies to everyone with access, Asthetix's own staff included → confidentiality clauses in contracts; platform admins have no clinical access (spec 03).

## 9. Pre-rollout gate (blocking go-live at a real clinic)

Runs during M5, before the first production deployment with real patient data. Owner: Zé Pedro. Every item needs written evidence in `docs/compliance/`.

| # | Item | Done when |
|---|---|---|
| G1 | **Re-run this research.** Check for: (a) the art. 29(7) portaria; (b) the Despacho 10918/2025 working group output or new retention rules; (c) new CNPD/ERS guidance or decisions on health platforms, access logging or authentication; (d) changes to Portaria 92/2024/1; (e) EHDS implementing acts; (f) AI Act guidance (if Phase 2 is near) | This memo updated, with a dated changelog |
| G2 | **Two-factor login decision.** Re-decide using G1 and the DPIA risk rating. **Enable authenticator-app codes for staff and doctors before go-live if** the portaria sets authentication requirements, if the DPIA rates authentication risk as high, or if the lawyer/DPO advises it. About 1 day of work (seam in spec 03 §1) | Decision recorded as an ADR |
| G3 | **Lawyer/DPO review**, one fixed-scope session: roles table (§1), linking consent text, retention (§2), art. 29(6) implementation (§3), DPA template, both privacy notices, professional log, minors | Written sign-off or list of changes, applied |
| G4 | DPIA completed (Asthetix template) and signed by the clinic | Signed PDF |
| G5 | Contracts: clinic ↔ Asthetix DPA; Clever Cloud (including the HDS contract and Cellar scope); Brevo DPA | Signed |
| G6 | Privacy notices published: Asthetix (patient account and linking); clinic template adapted by the pilot clinic | Live in the app |
| G7 | Records of processing (art. 30): Asthetix as controller and as processor | Document |
| G8 | Breach runbook (processor → clinic → CNPD within 72 h) rehearsed once | Rehearsal notes |
| G9 | Backup restore test | Documented (also in spec 07 M5) |

Repeat G1 + G3 before each new phase that changes the processing: 2b booking, 2c forms, 2d AI assistant, 3 second clinic, and any Phase 4 item that adds a new processor or data category (spec 07 §1).

## Sources

- Lei n.º 58/2019, art. 29 (official text, Diário da República): https://files.dre.pt/1s/2019/08/15100/0000300040.pdf, also quoted in full in the Ordem dos Médicos (Sul) document: https://www.omsul.pt/Portals/0/docs/ACESSO-A-INFORMACAO-2.pdf
- CNPD Deliberação 2019/494, list of disapplied provisions (DLA Piper): https://www.dlapiperdataprotection.com/index.html?t=law&c=PT
- Portaria n.º 92/2024/1 (minimum requirements for clínicas and consultórios médicos): https://files.diariodarepublica.pt/1s/2024/03/05000/0014300159.pdf
- Despacho n.º 10918/2025: https://diariodarepublica.pt/dr/detalhe/despacho/10918-2025-935495088 ; Cuatrecasas commentary: https://www.cuatrecasas.com/pt/portugal/farmaceutico-saude/art/conservacao-de-dados-de-saude-rumo-novas-regras
- ERS note on retention periods: https://ers.pt/pt/prestadores/alertas-de-supervisao-comunicados-e-informacoes/selecionar/informacoes/informacoes/nota-informativa-sobre-prazos-de-conservacao/
- Medical liability and the 20-year limitation period (case law): https://jurisprudencia.pt/acordao/198475/pdf ; https://jurisprudencia.pt/acordao/240651/pdf
- EDPB Guidelines 07/2020 (summary, Mayer Brown): https://www.mayerbrown.com/en/insights/publications/2020/09/european-data-protection-board-publishes-guidelines-on-the-concepts-of-controller-joint-controller-and-processor
- Doctolib privacy policy (dual role): https://res.cloudinary.com/doctolib/image/upload/v1616079024/legal/Privacy-policy-B2C-FR-sept20.pdf
- GDPR recital 91: https://gdpr-text.com/read/read/recital-91
- CNPD Regulamento 1/2018 (DPIA list, English translation by CCA): https://www.cca.law/xms/files/INSIGHTS_AND_MEDIA/informative_notes/a1regulation-12018.pdf
- EHDS, EHR system definition (European Commission): https://health.ec.europa.eu/ehealth-digital-health-and-care/certification-ehr-systems_en ; priority categories (Johner Institute): https://blog.johner-institute.com/regulatory-affairs/ehds-european-health-data-space/
- AI Act art. 50 timing after the Digital Omnibus: https://www.processexcellencenetwork.com/ai/articles/eu-ai-act-2026-what-actually-changed-and-what-deployers-still-must-do
