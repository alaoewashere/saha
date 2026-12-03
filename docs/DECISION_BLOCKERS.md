# Decision blockers and launch dependencies

As of Phase 0, all founder D01–D31 decisions are resolved. Items below are not permission to invent policy. Evidence remains pending until the named owner provides it. Phase 0 itself has no business-policy blocker.

## Genuine founder decision needed before affected implementation

| ID  | Issue                                                                                                      | Impact                                | Required resolution                                                                                                                                   |
| --- | ---------------------------------------------------------------------------------------------------------- | ------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| B01 | Verified partial customer funds remain after an underpayment correction window closes without full payment | Phase 4 terminal booking/refund state | Founder must specify disposition and customer/owner obligations; legal review may constrain the answer. Never auto-keep, auto-refund or auto-confirm. |
| B02 | Reschedule price-difference timing/outcome conflicts across approved specifications | Booking change approval and money transfer | See `14_PENDING_DECISIONS.md` §7. Show the price delta before a decision; do not finalize price-changing reschedules until proof timing, lower-price/refund treatment, coupon behavior and approval sequence are reconciled. |
| B03 | Subscription-proof visibility differs between approved specifications | Owner proof viewer and Storage authorization | See `14_PENDING_DECISIONS.md` §7. Until resolved, only Super Admin may access proof files; owners see their own submission status and decision. |

## External, product and operational dependencies

| ID                        | Owner                       | Evidence required                                                        | Gate                  |
| ------------------------- | --------------------------- | ------------------------------------------------------------------------ | --------------------- |
| O01 SMS/OTP               | Engineering + operations    | Iraq/Türkiye tested routes, delivery, registration, abuse limits         | Public booking        |
| O02 Push                  | Engineering                 | APNs/FCM/Web Push retries, dedupe, permissions                           | Pilot alerts          |
| O03 Bank destinations     | Operations + admin          | Verified per-field owner account and Saha subscription accounts          | Live transfers        |
| O04 Legal/tax/privacy     | Qualified counsel + finance | Country-specific review and written disposition                          | Public launch         |
| O05 App stores            | Product + engineering       | Developer accounts, policies, disclosure, approval                       | Distribution          |
| O06 Field readiness       | Operations                  | Identity, location, receiving account, media, hours, price, active state | Each field activation |
| O07 Support coverage      | Operations                  | Urgent 24/7 staffing and market-local daily schedule                     | Pilot support         |
| O08 Priority taxonomy     | Product + engineering       | Category-to-priority mapping, override behavior                          | Support launch        |
| O09 SLA semantics/DST     | Product + engineering       | First-response definition, pause/reopen/DST examples                     | Support launch        |
| O10 Offline support       | Engineering                 | Durable retry and truthful receipt acknowledgment                        | Support launch        |
| O11 Attachment controls   | Security + engineering      | MIME/size/malware/retention limits and test evidence                     | Support launch        |
| O12 Analytics definitions | Product + engineering       | Denominators, rating versions, reopened ticket rules                     | Reporting launch      |
| O13 Pilot readiness       | Product + admin             | Reviewable report and recorded admin decision                            | Expansion             |
| O14 Operations            | Engineering + operations    | Secrets, monitoring, backup/restore, rollback, incident runbooks         | Pilot                 |
| O15 Data governance       | Legal + engineering         | Hosting, retention, deletion and legal-hold rules per market             | Public launch         |

All O items are currently **open, evidence not supplied**. The detailed authoritative wording is in `14_PENDING_DECISIONS.md` §3. Credentials supplied in conversation are not copied into this repo or treated as proof of any gate. Supabase production access remains deliberately disconnected.
