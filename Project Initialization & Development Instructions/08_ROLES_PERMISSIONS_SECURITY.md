# SAHA — 08_ROLES_PERMISSIONS_SECURITY.md

**Version:** 1.0 | **Date:** 2026-11-17 | **Status:** DRAFT — awaiting founder approval  
**Language:** English | **Scope:** Iraq and Türkiye MVP  
**Approved references:** `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS.md`.

> **Codex rule:** APPROVED means an existing founder decision; PROPOSED means technical guidance, not a new business decision; OPEN means unresolved. Never invent permissions or financial rules. Enforce authorization in trusted backend operations and Supabase RLS, not just in the UI. Never ship a Supabase service-role key in Flutter or browser code.

> **SUPERSEDING FOUNDER-APPROVED AUTH UPDATES (2026-11-20 through 2026-11-25):** The permanent Super Admin sign-in is email + password, then one of exactly three private reusable access codes. This decision replaces Super Admin TOTP and recovery codes for privileged application authorization. Codes are 256-bit random values; store only per-code bcrypt verifiers (cost 12); never call this Supabase AAL2. RLS requires the active role, current Auth session, and a nonexpired/nonrevoked code authorization bound to that exact Auth session. Keep 15-minute inactivity and 12-hour absolute Super Admin session limits, lifecycle/audit invariants, and identity-verified owner-operated recovery. Venue Owners use Google OAuth or passwordless email magic links and may self-register (D35–D36); registration grants no role or venue membership. Customer authentication is unchanged. Until the forward-only migration is separately applied, Development continues to use its prior deployed policy.

## 1. Goals and trust boundaries

Saha has Flutter customer applications, Next.js owner and Super Admin dashboards, and a Supabase backend. Protect customer identity, venue isolation, booking availability, payment evidence, refund records, subscriptions, promotions, reimbursements, and audit trails. Public catalog content must be separate from confidential booking and financial information. Every privileged action must verify both **who** is acting and **which resource** they may affect, plus the current business state.

## 2. MVP roles (APPROVED)

| Principal | Identity | Scope |
|---|---|---|
| Anonymous | Unauthenticated | Read approved published venue/pitch catalog and nonprivate availability; no booking completion |
| Customer | Phone OTP-verified account | Own profile, bookings, transfer evidence, refund/dispute cases and eligible reviews |
| Venue Admin | Authenticated venue owner | One admin account per venue; account may own multiple venues, each with distinct access and subscription |
| Super Admin | One platform account, email/password + one of three private access codes | Platform-wide approvals, subscriptions, disputes, fraud, transfers and policy settings |
| System worker | Backend service identity, not business role | Narrow scheduled/transactional jobs only |

No venue staff, Support Admin, Finance Admin or Market Manager roles in MVP. Design membership records to allow future expansion without granting extra privileges today.

## 3. Authentication and account security

### 3.1 Customer
- Browse without login; OTP verification required to **complete** a booking.
- Support +964 and +90; phone prefix and interface language do not determine the chosen market.
- An authenticated customer may use either Iraq or Türkiye market.
- **PROPOSED:** Rate-limit OTP issuance/verification, bind challenges to purpose and expiration, prevent replay and account enumeration, and use secure device token storage.

### 3.2 Venue owner
- Owner logs in to manage assigned venues only.
- **FOUNDER-APPROVED UPDATE (2026-11-22, D33; sign-in method superseded by D35):** Venue owners may self-register. Auth registration does not grant owner role, venue membership, or access to another user's application. Phone verification for sensitive account/payment-destination changes remains required.
- **FOUNDER-APPROVED UPDATE (2026-11-25, D35):** Venue owners sign in or self-register with a one-time email magic link. The link confirms the email and creates an Auth identity when needed. Registration alone grants no owner role, venue membership, or access to another user's application. This supersedes D33 only on owner sign-in method; customer authentication, sensitive owner phone verification, and Super Admin authentication remain unchanged.
- **FOUNDER-APPROVED UPDATE (2026-11-25, D36):** Google OAuth is an additional owner sign-in/self-registration method. A Google-authenticated account receives no owner role, venue membership, or access to another user's application until existing application review/linking rules are met. Keep customer authentication, sensitive owner phone verification, and Super Admin authentication unchanged.
- Fresh OTP is required before adding/changing sensitive payment destination details whenever the audited `owner_payment_details_otp_required` setting is enabled. Development read-back on 2026-12-01 showed the separate setting is false; D39 does not change it.
- Owner phone change requires verification of old and new numbers where possible.
- If old number is lost, **Super Admin manually verifies identity and venue relationship**; no email-only automatic recovery.
- After approved phone change, revoke other device sessions, preserve newly verified current session, and notify owner.
- **PROPOSED:** Revalidate active venue membership on every privileged request; cached JWT claims alone must not preserve access after transfer.

### 3.3 Super Admin
- Mandatory email/password followed by one of three reusable, high-entropy private access codes; password-only sessions cannot read or use privileged resources.
- Verify access codes only server-side against salted bcrypt verifiers. Bind the short-lived authorization to the verified user and exact Supabase Auth `session_id`; never imply AAL2 or TOTP.
- Apply the existing 15-minute inactivity and 12-hour absolute session limits, rate-limit failed codes, revoke authorization on logout/rotation/role revocation, and audit security events.
- **PROPOSED:** Step-up authentication for high-impact actions (fraud debt waivers, ownership transfer, payment destination administration), with audit and session revocation controls.
- Recovery after losing all codes requires documented identity verification and the database-owner-only audited reset procedure in `docs/security/SUPER_ADMIN_ACCESS_CODES.md`; email or password alone cannot restore code authorization.

## 4. Permission matrix

Legend: R = read, C = create/request, U = update, A = approve/decide, — = denied. All access is limited to own customer records or assigned venue, as applicable.

| Resource/action | Anonymous | Customer | Venue Admin | Super Admin |
|---|---|---|---|---|
| Published venue catalog and available slots | R | R | R | R |
| Draft venue application | — | — | C/R/U own | R/A |
| Approve/reject venue publication | — | — | — | A |
| Approved venue name/address/map change | — | — | Request own | A |
| Pitch photos, price, hours | — | — | U own subject to bookings | U/A exceptional |
| Publish pitch video | — | — | Submit own | A |
| Customer profile | — | R/U own | — | Limited authorized access |
| Create app booking hold | — | C own after OTP | — | Exceptional audited intervention |
| Upload customer transfer receipt | — | C own | R own venue | R authorized dispute |
| Verify booking funds and approve receipt | — | — | A own venue | Dispute adjudication only |
| Create manual booking | — | — | C own venue | Exceptional audited action |
| Request reschedule | — | C own | A own venue request | Exceptional adjudication |
| Unilateral cancellation of paid confirmed booking | — | Policy-based own cancellation | **—** | A exceptional process |
| Refund request and case | — | C/R own | R/U own venue | A on exception/dispute |
| Upload refund proof | — | — | C own venue | R/A adjudication |
| Confirm receipt of refund | — | A own | — | Adjudicate disputed case |
| Upload Saha subscription payment proof | — | — | C own venue | R |
| Verify/approve Saha subscription funds | — | — | **—** | A |
| Set subscription prices or adjust days | — | — | — | A |
| Create/deactivate promo codes | — | — | — | C/U/A |
| Consent to venue-funded promo | — | — | A own venue | R |
| View reimbursement ledger | — | — | R own venue | R all |
| Dispute reimbursement amount | — | — | C own venue | A |
| Freeze reimbursement or adjust fraud debt | — | — | — | A |
| Appeal fraud decision | — | — | C own affected decision | A decide |
| Request venue ownership transfer | — | — | C own venue | A final approval |
| Accept/reject incoming transfer | — | — | A as verified incoming owner | A final approval |
| Platform audit log | — | — | Limited own activity | R all |
| Suspend/reinstate venue or pitch | — | — | Report incident | A |

**Payment authority is receiver-specific:** Owner verifies money transferred **to the owner** for bookings. Super Admin alone verifies money transferred **to Saha** for subscriptions. A submitted receipt is never proof of actual receipt of money.

## 5. Customer isolation and privacy

- Customer can read only their own booking, receipts, refund case, dispute messages and private notifications.
- Venue admin sees only the minimum customer/contact/transfer data required to fulfill bookings in assigned venues.
- Customer reviews are allowed only after completed real bookings: 1–5 stars and immutable text; no photos.
- Account deletion is supported; delete/anonymize personal data while retaining financial/booking records where law requires. Retention differs by market and requires legal review.
- Public catalog/reviews must not leak customer phone, payment reference, private documents or booking IDs.

## 6. Venue authorization and ownership boundaries

- Every venue-scoped query must validate current venue membership, not merely a supplied `venue_id`.
- An owner can manage multiple venues, but no data access crosses to venues not currently assigned.
- Venue registration remains unpublished until Super Admin approval. Changes to approved name/address/map require approval; previous published values remain until approved.
- Owner may update photos, price and hours without preapproval but cannot alter already booked slots; video publication requires Super Admin approval.
- Payment destination additions/edits follow the audited owner-edit OTP runtime setting;
- Temporary D39 exception: while owner SMS/OTP is unavailable, only a Super Admin may record a separately audited manual payment check for an otherwise eligible field's publication. An unverified owner phone always requires this current field-scoped record regardless of the owner-edit OTP setting. The check does not mark the phone verified or bypass active verified-owner assignment, malware scanning, subscription or other publication checks. Development's separate owner-edit OTP setting read false on 2026-12-01; D39 does not modify it.
- Suspension blocks ordinary pitch edits/new bookings while allowing owner to view history and process refunds/disputes.
- Administrative/financial suspension does not automatically cancel confirmed bookings; unsafe pitch can trigger admin-mediated cancellation and refunds.

## 7. Booking and financial authorization invariants

1. Customer booking holds require verified OTP and server-side calendar/entitlement checks.
2. Receipt uploads require ownership of active hold and valid server deadline.
3. Receipt approval requires assigned venue admin and actual verified transfer; upload alone never confirms.
4. Booking holds, manual bookings and reschedule candidates use atomic conflict prevention.
5. Owner cannot unilaterally cancel paid confirmed app booking; exceptional Super Admin process requires reason, evidence, customer notification and audit.
6. Customer cancellation cutoff is at least 3 hours before start for full refund of **actual verified amount paid**; late cancellation ordinarily nonrefundable.
7. One successful reschedule per booking, one active request, owner 30-minute decision window, original booking protected.
8. Refund installments cannot exceed authorized remaining refund; owner proof does not constitute customer receipt confirmation.
9. Customer silence after 48 hours never auto-confirms refund.
10. Late transfer cannot resurrect an expired hold; create separate financial case.
11. Manual bookings must respect the same slot conflicts and subscription/venue restrictions.
12. Admin overrides and exceptions must have reason and immutable audit entry.

## 8. Subscription, promo and reimbursement security

- One subscription per venue. Owner uploads proof; **only Super Admin** verifies Saha's actual receipt and approves/rejects, including manual activation with mandatory reason and audit.
- Grace period is 3 days after expiry. After grace, block **new app and manual bookings** but preserve confirmed booking/refund handling.
- Only Super Admin creates customer promo codes; owner may explicitly consent to venue-funded campaigns affecting their venue.
- Promo is available only for 100% upfront bookings, not 50% deposits; one code per booking and one confirmed redemption per customer/code unless eligible restoration.
- Reimbursement ledger is private per venue. Owner can dispute own reimbursement with evidence; only Super Admin can freeze amounts or decide disputes.
- Freeze disputed/suspicious **portion only**, permitting unrelated reimbursement to proceed in weekly settlements.
- Fraud debts may be offset only against future Saha-funded reimbursements, **never customer booking/refund funds**.
- Super Admin alone decides fraud findings, sanctions, debt corrections/waivers and appeals; record reasons and prior/new amounts.
- One formal fraud appeal per decision within 14 calendar days of notification; Super Admin decision due within 7 calendar days of submission. Appeal does not automatically lift sanctions.

## 9. Ownership transfer security

**APPROVED:** Current and incoming owners explicitly consent; incoming owner has verified account; Super Admin verifies identity/authority and approves transfer. Sale contract is not always mandatory but supporting evidence may be required case by case. Review debts, refunds and disputes before execution. Existing confirmed bookings, legitimate reviews, history and subscription expiry persist. Notify customers. Rejection or withdrawal before execution leaves current ownership unchanged. After execution, old owner loses all access to transferred venue while keeping other venues; outstanding personal obligations need separate secure access and cannot be silently erased.

**PROPOSED atomic implementation:**
1. Lock venue ownership/membership and pending transfer request.
2. Validate current owner, verified incoming owner, both consents, final admin approval and documented obligations.
3. In one transaction revoke prior venue membership, grant incoming membership, record transfer event and audit.
4. Force fresh membership validation and revoke relevant stale sessions/cache.
5. Notify parties after commit; failure to notify cannot undo completed transfer.

**OPEN:** Exact consent evidence format, access mechanism for former owner's historical liabilities and local legal treatment of debt transfer.

## 10. Supabase RLS architecture (PROPOSED)

RLS must be enabled on all client-accessible tables. No unrestricted `USING (true)` policies for private resources. Use `auth.uid()` plus trusted membership checks. Suggested helpers:

- `is_super_admin(uid)` — server-trusted role mapping and privileged session assurance.
- `owns_venue(uid, venue_id)` — current active owner membership.
- `is_booking_customer(uid, booking_id)` — own booking.
- `can_view_financial_case(uid, case_id)` — scoped parties or authorized Super Admin.
- `is_published_pitch(pitch_id)` — approved venue/pitch, nonrestricted public catalog projection.

**Policy intentions:**

| Data family | Anonymous | Customer | Owner | Super Admin |
|---|---|---|---|---|
| Public venue/pitch catalog | Read published | Read | Edit assigned via authorized operation | Manage |
| Draft venue applications | No | No | Own | Review |
| Booking holds and confirmed bookings | No | Own | Assigned venue | Authorized |
| Transfer/refund evidence | No | Own | Assigned venue | Authorized dispute review |
| Payment destination records | No public bulk read | Selected active booking snapshot | Assigned venue | Authorized |
| Subscription proofs | No | No | Assigned venue | All |
| Promo redemption | No | Own summary | Related venue summary | All |
| Reimbursement/fraud records | No | No | Assigned venue relevant records | All |
| Refund-only chat | No | Own case | Assigned venue case | Authorized |
| Audit | No | Limited own view if implemented | Limited own view | All |

Use vetted server RPC/Edge Functions/Next.js server routes for privileged writes and financial transitions; deny arbitrary client writes to ledger and audit tables. For `SECURITY DEFINER` functions fix `search_path`, restrict `EXECUTE`, validate resource IDs and ensure privilege checks cannot be bypassed. RLS alone is insufficient for business state transitions.

## 11. Storage and evidence protection

| Asset | Visibility | Upload authority | Approval/view |
|---|---|---|---|
| Venue photos | Public once venue/pitch published | Assigned owner | Moderation if reported |
| Pitch video | Private until approved | Assigned owner | Super Admin approves publication |
| Booking transfer receipt | Private | Booking customer | Assigned owner; admin dispute |
| Replacement receipt | Private, new version | Booking customer | Assigned owner; admin dispute |
| Subscription proof | Private | Assigned owner | Super Admin |
| Refund proof | Private | Assigned owner | Customer; admin dispute |
| Dispute attachments | Private | Authorized case parties | Authorized parties/admin |
| Ownership transfer evidence | Private | Verified request parties | Super Admin |
| Fraud evidence | Highly restricted | Authorized parties/admin | Super Admin |

**PROPOSED:** Private Storage buckets for financial documents, short-lived signed URLs only after authorization, immutable original evidence, timestamped supplements, validated MIME/size, safe filenames, malware scanning where practical. Never publish bank statements, receipts, tokens or recovery codes.

## 12. Audit log

**APPROVED:** Log subscription approvals/rejections/overrides, venue approvals, sensitive edits, owner payment verification, cancellation/reschedule exceptions, refund cases, promo funding/consent, reimbursement freeze/payout, fraud findings/debt changes/appeals, suspension, account recovery and ownership transfer.

**PROPOSED event fields:** `event_id`, `actor_user_id`, `actor_role`, `action`, `venue_id`, `pitch_id`, `resource_type`, `resource_id`, `old_state`, `new_state`, `reason`, `evidence_refs`, `request_id`, `idempotency_key`, `server_occurred_at`, `policy_version`.

Audit must be append-only and noneditable by ordinary clients. Use privacy-conscious metadata; never log OTP plaintext, passwords, TOTP seeds, session tokens or full sensitive payment account details. Admin reads full audit; owner sees only appropriate own-venue history.

## 13. Threat controls and operational safeguards

| Threat | Required control |
|---|---|
| Cross-venue IDOR | Current membership authorization + RLS |
| Cross-customer booking leakage | Booking ownership checks + private evidence |
| Fake payment verification | Trusted owner verification, no direct client status mutation |
| Owner approving Saha subscription | Super Admin-only operation |
| Compromised owner phone | Manual Super Admin recovery, revoke sessions |
| Compromised Super Admin password | Three high-entropy access codes, rate limits, short-lived session authorization, recovery controls |
| OTP abuse | Rate limits, purpose binding, replay prevention |
| Double booking | Database transaction/exclusion or equivalent atomic claim |
| Duplicate financial operation | Idempotency and append-only ledger |
| Stale access after transfer | Atomic membership swap + live authorization |
| Unauthorized destination change | Fresh OTP, audit and immutable booking snapshot |
| Leaked service role | Server-only secrets, bundle/CI checks |
| Evidence tampering | Immutable versions and scoped Storage access |
| Admin misuse | Reason, evidence, actor audit and high-impact step-up |
| Notification leakage | Minimal redacted payload, secure deep links |

**PROPOSED:** Alert on suspicious OTP/MFA patterns, unexpected membership changes, duplicate proof references, unusually large refund/debt adjustments and evidence access anomalies. Document incident response, recovery, secret rotation and legally required notices.

## 14. Privacy and deletion

Customer deletion must remove/anonymize personal data where appropriate while retaining legally required booking, payment, refund and dispute records. Separate identity data from transaction evidence where feasible; limit post-completion customer-data exposure. Iraq and Türkiye may impose different retention, privacy notice, consumer protection and cross-border transfer obligations. **OPEN/P0:** Obtain country-specific legal review before production.

## 15. Security acceptance tests

| ID | Scenario | Expected result |
|---|---|---|
| SEC-01 | Anonymous reads approved venue | Allowed |
| SEC-02 | Anonymous accesses receipt | Denied |
| SEC-03 | Customer A reads customer B booking | Denied |
| SEC-04 | Customer without OTP completes booking | Denied |
| SEC-05 | Owner A reads venue B bookings | Denied |
| SEC-06 | Owner manages two assigned venues | Both allowed, other venues denied |
| SEC-07 | Owner approves own subscription proof | Denied |
| SEC-08 | Super Admin approves subscription after MFA | Allowed, audited |
| SEC-09 | Super Admin password-only session invokes admin action | Denied |
| SEC-10 | Owner edits payment destination without fresh OTP | Denied |
| SEC-11 | Owner changes destination after hold | Old booking snapshot unchanged |
| SEC-12 | Lost owner phone recovered via email only | Denied; manual review required |
| SEC-13 | Owner phone change completed | Other sessions revoked |
| SEC-14 | Owner directly cancels paid confirmed booking | Denied |
| SEC-15 | Suspended pitch owner handles refund | Allowed |
| SEC-16 | Owner reads another venue's refund proof | Denied |
| SEC-17 | Venue-funded promo without explicit consent | Unavailable for that venue |
| SEC-18 | Owner attempts promo creation | Denied |
| SEC-19 | Owner attempts reimbursement freeze | Denied |
| SEC-20 | Owner disputes own reimbursement | Allowed, audited |
| SEC-21 | Owner appeals unrelated venue fraud decision | Denied |
| SEC-22 | Super Admin changes debt without reason | Denied |
| SEC-23 | Former owner accesses transferred venue | Denied immediately after execution |
| SEC-24 | Former owner accesses another retained venue | Allowed |
| SEC-25 | Incoming owner rejects transfer | No membership change |
| SEC-26 | Unapproved video requested publicly | Denied |
| SEC-27 | Customer overwrites submitted receipt | Denied; append replacement |
| SEC-28 | Client writes verified payment ledger directly | Denied |
| SEC-29 | Refund operation retried | One financial operation only |
| SEC-30 | Public API bulk-exposes venue bank details | Denied |
| SEC-31 | Inspect Flutter/web bundles | No service-role key |
| SEC-32 | Privileged override executed | Reason, actor and state in audit |
| SEC-33 | Customer deletion | Retention-aware anonymization/deletion |
| SEC-34 | Owner creates manual booking after grace expiry | Denied |
| SEC-35 | One pitch restricted | Other pitches unaffected unless separately restricted |
| SEC-36 | Customer switches Iraq/Türkiye market | No authorization elevation |

## 16. Open decisions and dependencies

| ID | Priority | Question | Owner |
|---|---|---|---|
| OPEN-SEC-01 | P0 | SMS OTP vendor and delivery coverage in both markets | Engineering/Operations |
| OPEN-SEC-02 | P0 | Iraq/Türkiye privacy, retention and legal compliance | Legal |
| OPEN-SEC-03 | P0 | Validate chosen Supabase Auth/MFA features and production configuration | Engineering |
| OPEN-SEC-04 | P0 | Sole Super Admin loss-of-MFA emergency recovery | Founder/Security |
| OPEN-SEC-05 | P1 | OTP resend/attempt limits and session lifetime | Security/Product |
| OPEN-SEC-06 | P1 | Step-up MFA thresholds | Security/Product |
| OPEN-SEC-07 | P1 | Upload MIME/size limits and malware scanning | Engineering |
| OPEN-SEC-08 | P1 | Audit retention and personal-data export policy | Legal/Engineering |
| OPEN-SEC-09 | P1 | Former owner access to historic liabilities after transfer | Founder/Legal |
| OPEN-SEC-10 | P1 | Transfer consent evidence format | Founder/Legal |
| OPEN-SEC-11 | P1 | Incident response and breach notification | Security/Legal |
| OPEN-SEC-12 | P1 | Public review display/anonymization conventions | Product |
| OPEN-SEC-13 | P1 | Final RLS helper functions, policies and Storage grants | Engineering |
| OPEN-SEC-14 | P1 | Scope of Super Admin customer-data access for support | Product/Security |

Track these in `14_PENDING_DECISIONS.md`. Existing unresolved items in the approved booking and subscriptions files remain unresolved.

## 17. Founder approval checklist

- [ ] Roles and one-owner-per-venue model correct.
- [ ] Customer OTP and Super Admin password-plus-access-code authorization correct.
- [ ] Payment verification authority correctly separated.
- [ ] Cross-venue and cross-customer isolation correct.
- [ ] Booking/refund/suspension permissions correct.
- [ ] Promo, reimbursement and fraud authority correct.
- [ ] Ownership transfer revokes old owner access.
- [ ] Audit, evidence and deletion protections sufficient.
- [ ] OPEN decisions remain open.
- [ ] Approve this draft or request corrections.

**End of draft — `08_ROLES_PERMISSIONS_SECURITY.md`.**
