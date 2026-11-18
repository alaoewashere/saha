# SAHA documentation audit — Phase 0

Date: 2026-11-18. Scope: the repository's 21 inherited specification/decision files, read under `Project Initialization & Development Instructions/AGENTS.md` and the founder's explicit approval of the 06 v2.0 and 07 v2.1 revisions. This audit records precedence; it does not promote other standalone files that still say draft to founder-approved status.

## Authority and reading order

1. Latest explicit founder-approved decision, including D01–D31 and the independent-field model.
2. Founder-approved domain revisions: `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` and `07_DATABASE_AND_BACKEND_v2.1.md`.
3. Compatible approved business rules in the numbered domain documents; proposed technical details in those files remain proposals.
4. Product context and older blueprint material only when compatible. Examples and test fixtures do not set policy.

Read the numbered documents 00 through 14 in order. For 03, the on-disk file is `03_VENUE_OWNER_DASHBOARD-2.md`. Then consult the historical blueprints and Q01–Q52 records for provenance. `14_PENDING_DECISIONS.md` contains **31 resolved** founder decisions and **15 open execution dependencies**, not 31 pending approvals.

## Exact inventory

All paths below are relative to `Project Initialization & Development Instructions/`. The filenames are literal on-disk names.

| File                                     | Role / version                   | Current authority                                                                                           |
| ---------------------------------------- | -------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| `AGENTS.md`                              | Agent instructions, 2026-11-17   | Reading order and precedence; corrected filename note                                                       |
| `00_MASTER_PROJECT_CONTEXT.md`           | Context, unversioned             | Compatible context; old multi-pitch wording superseded                                                      |
| `01_PRODUCT_REQUIREMENTS.md`             | PRD, unversioned                 | Compatible business scope; old hierarchy superseded                                                         |
| `02_CUSTOMER_APP_SPECIFICATION.md`       | Customer, unversioned            | Compatible journeys; D01–D15 prevail on changed details                                                     |
| `03_VENUE_OWNER_DASHBOARD-2.md`          | Owner, revised filename          | Actual owner specification; standalone draft labels retained                                                |
| `04_SUPER_ADMIN_DASHBOARD.md`            | Admin, unversioned               | Compatible admin requirements; proposed UX remains proposal                                                 |
| `05_BOOKING_AND_PAYMENT_ENGINE.md`       | Booking/payment, unversioned     | Compatible booking and transfer rules; draft technical details reviewed before implementation               |
| `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` | Subscription/promo v2.0          | **Founder-approved controlling domain revision**                                                            |
| `07_DATABASE_AND_BACKEND_v2.1.md`        | Backend v2.1                     | **Founder-approved controlling domain revision**; illustrative legacy SQL is not a second child-pitch model |
| `08_ROLES_PERMISSIONS_SECURITY.md`       | Security, unversioned            | Compatible access/security rules                                                                            |
| `09_UI_UX_DESIGN_SYSTEM.md`              | UX, unversioned                  | Compatible design guidance; D07–D11 override older settings                                                 |
| `10_NOTIFICATIONS_AND_REVIEWS.md`        | Notification/review, unversioned | Compatible details; D01–D06 override older reminders/reviews                                                |
| `11_TECHNICAL_ARCHITECTURE.md`           | Architecture, unversioned        | Technical proposals, not business-rule authority                                                            |
| `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`  | Test cases, unversioned          | Test catalog, adapted to latest approved rules                                                              |
| `13_DEVELOPMENT_ROADMAP.md`              | Historic roadmap, unversioned    | Sequencing guidance; stale 06/07 approval note superseded                                                   |
| `14_PENDING_DECISIONS.md`                | D01–D31 + O01–O15                | **All D rows approved**; O rows remain open dependencies                                                    |
| `SAHA_MASTER_BLUEPRINT.md`               | Original blueprint               | Historical background only                                                                                  |
| `SAHA_MASTER_BLUEPRINT_v2_COMPLETE.md`   | Revised blueprint                | Historical background; Q decisions cross-checked with approved numbered specs                               |
| `SAHA_MASTER_BLUEPRINT_v2_COMPLETE.txt`  | Text companion to v2             | Historical duplicate/companion, not independent authority                                                   |
| `SAHA_NEW_DECISIONS_Q01_Q52.md`          | Earlier Q01–Q52 decisions        | Provenance; only compatible later ratifications control                                                     |
| `SAHA_OPEN_ITEMS_AFTER_Q52.md`           | Earlier open-item register       | Historical; current O01–O15 register controls launch dependencies                                           |

## Broken references and reconciliation

| Referenced name / claim                        | Actual position                                 | Resolution                                                                               |
| ---------------------------------------------- | ----------------------------------------------- | ---------------------------------------------------------------------------------------- |
| `03_VENUE_OWNER_DASHBOARD.md`                  | Missing; actual `03_VENUE_OWNER_DASHBOARD-2.md` | Corrected active `AGENTS.md`; use this crosswalk for preserved older files.              |
| `06_SUBSCRIPTIONS_AND_DISCOUNTS.md`            | Missing; actual `_v2.0.md`                      | Founder-approved v2.0 controls.                                                          |
| `07_DATABASE_AND_BACKEND.md`                   | Missing; actual `_v2.1.md`                      | Founder-approved v2.1 controls.                                                          |
| `00_MASTER_PROJECT_CONTEXT_AR.md`              | Missing                                         | No Arabic companion is present; do not infer extra policy from its mention.              |
| 13 roadmap says 06/07 revisions await approval | Outdated after founder's explicit approval      | Annotated the roadmap with the approval update while retaining its historical statement. |
| In-file draft statuses of 06/07                | Outdated approval metadata                      | Explicit founder approval controls; preserve original status text for provenance.        |

Older files also use the unversioned 03/06/07 references internally. They are retained as historical text; future edits should point to this crosswalk and the exact on-disk names. This avoids silently rewriting historical specifications.

## Material contradictions and authoritative interpretation

| Older/inconsistent text                                                                                   | Governing requirement                                                 | Implementation consequence                                                                                                  |
| --------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| Facility with several bookable pitches and one subscription in older 00/01, blueprint, and examples in 07 | Independent-field model, 06 v2.0, 07 v2.1, `14` cross-document rule 1 | One physical field = one `venues.id`; owner may have many fields. No `pitches` child inventory or shared subscription.      |
| `pitch_id` and child-pitch SQL in 07 examples                                                             | 07 v2.1 §§2–4 explicit canonical model                                | Translate legacy `pitch_id` only as a 1:1 alias if needed; migrations use `venue_id`. Do not execute example SQL unchanged. |
| Old 13 roadmap says 06/07 are unapproved                                                                  | Founder approval in this session                                      | Treat them as controlling; older draft markers are history.                                                                 |
| Earlier reminder/review/privacy wording                                                                   | D01–D06                                                               | 24h/2h reminders; 1,000 character review; manual linkage; text-only moderation retains stars; reviewer name abbreviated.    |
| Older single-theme or fixed-language UX                                                                   | D07–D11                                                               | Three languages, English fallback, RTL, system theme plus override, country/city preferences independent of language.       |
| Earlier pilot assumptions of fixed quota or restricted customer access                                    | D12–D15                                                               | Public two-market pilot, no fixed venue count, only activated fields bookable, honest empty cities.                         |
| Generic support chat or older ticket behavior                                                             | D16–D30                                                               | Ticket-scoped support distinct from refund dispute chat; attachment, reopening, SLA, rating and analytics rules as decided. |
| Automated pilot expansion criteria                                                                        | D31                                                                   | Super Admin records a readiness decision; no mandatory numeric threshold.                                                   |

## Completeness and unresolved matters

Approved business rules include 60-minute aligned 1–3 hour slots, 30-minute minimum lead, 14 local calendar days, transactional holds, direct owner bank transfers, verified receipts, refund based on verified funds, per-field calendar-month trial/subscription, controlled promotions, and field-specific reimbursements. Their detailed tests are mapped in `REQUIREMENTS_TRACEABILITY.md`.

**Genuine policy blocker for the affected financial path:** the handling of verified partial funds if an underpayment correction window expires without enough money needs a recorded founder decision before that path is finalized. We will not infer automatic cancellation, retention, or refund. Phase 0 is unaffected.

**Technical choices awaiting design validation:** exact RLS schema, exclusion constraints, API contract format, job scheduler, mobile state management, and web component boundaries. These can be proposed and tested without changing business rules. Support priority taxonomy, precise SLA first-response event/pause semantics, attachment byte limits, and analytics denominators need product/engineering configuration before support launch (O08–O12).

**External launch dependencies:** O01–O15 cover SMS, push, real bank details, legal/tax/privacy review, app stores, field readiness, staffing, support operations, storage security, observability, and data governance. They are tracked separately in `DECISION_BLOCKERS.md`. None is fabricated or represented as complete.
