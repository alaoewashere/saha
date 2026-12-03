# Super Admin reference comparison — 30 November 2026

## Capture set and comparison basis

The directory contains 135 authenticated Development captures, 135 captures of the supplied static reference, and 135 side-by-side comparison images. The 15 screens are captured in English/light, Arabic/dark, and Turkish/dark at 390×844, 768×1024, and 1440×900. Capture stems use `<screen>-<locale>-<theme>-<width>x<height>-<live|reference|comparison>.jpg`.

The reference supplied for this task is [`SAHA – Administration.html`](../../reference/SAHA%20%E2%80%93%20Administration.html). The separately named `super-admin.html` is absent. The HTML reference contains English prototype copy and sample records; the authenticated live screens use Development data and translated Arabic/Turkish UI. Accordingly, differences in records and translated text are expected and are not replaced with fabricated prototype data.

## Differences shared across screens

| Area | Remaining difference |
| --- | --- |
| Navigation | The live app includes its language control and Sign out action. On small screens it uses a five-item bottom bar and a More sheet for secondary sections; the prototype's navigation labels, icons, active badge, and item spacing differ. Badge counts also reflect Development's real queue. |
| Responsive layout | Both use the same pale mint/green palette, rounded content surface, and compact rows. Exact card widths, row heights, padding, line wrapping, and text baselines still vary slightly at all three viewport sizes. Long real names and translated Arabic/Turkish strings wrap differently from the shorter English prototype labels. |
| Language and direction | The reference is English and left-to-right only. Arabic uses translated right-to-left copy; Turkish uses translated left-to-right copy. This changes line lengths, number/currency placement, and pill wrapping. The app keeps currency codes with their own market totals. |
| Live data | Development data does not match the reference's invented queue, identities, amounts, event dates, or statuses. Empty live states are retained where the corresponding Development query has no records. |
| Motion | Comparisons are still frames captured after the page settled. The reference has an entrance transition and animated chart bars. The capture does not measure timing, easing, or reduced-motion behavior, so motion parity remains unverified. |

## Screen-by-screen differences

| Screen | Remaining differences in layout, spacing, copy, and content |
| --- | --- |
| Home | The live greeting uses the current local time (“Good evening” in this capture); the reference always says “Good morning.” Live counts show 2 of 3 fields published, 3 owners, and 9 open cities; the reference has 2 of 3, 3, and 6. The live “Also waiting” section is empty while the reference shows a payment and a refund. Latest field names, locations, prices, and statuses come from Development. |
| Applications | Live has three approved Development applications; the reference has four, including a pending review row. The real owner/date values produce different wrapping at phone width. Filter labels and the list composition otherwise follow the reference. |
| Fields | The live list shows the current three fields with their Development city, price, owner, and publication status. The reference has a different four-row sample list. Long field/owner names and status placement wrap differently at phone width. |
| Bookings | Live shows four Development bookings, including Paid and Expired states, real dates, players, and IQD amounts. The reference shows three fictional booking/payment rows with different decisions. The live amount and timestamp details make some phone rows taller. |
| Owners | The live owner names and assigned fields come from Development. Contact details and management actions remain available in the expanded record, while the collapsed row follows the reference's compact name/field layout. Long owner names wrap or truncate differently. |
| Customers | Live shows the current customer records, booking counts, and suspension status. Several Development profiles have no display name, so the backend's truthful “Customer” fallback appears; the reference has named sample customers. Opening a row exposes its email and booking details. |
| Subscriptions | Live displays the three current subscriptions and their actual owner, amount, trial/paid status, and remaining trial days. The reference has different sample owners, statuses, and trial lengths. Long owner names wrap within the live row. |
| Payments | Development currently has no subscription payment proofs awaiting review, so live shows the empty-state copy. The reference shows a pending Arena 99 payment and a confirmation flow. |
| Disputes and refunds | Development currently has no open refund or dispute cases, so live shows its empty state. The reference shows case D-31, a refund decision, and an evidence attachment. |
| Reviews | Development currently has no submitted reviews, so live shows its empty state. The reference shows two published reviews and a hide-with-reason flow. |
| Notifications | The Development feed is empty and live says the administrator is caught up. The reference shows three recent application, payment, and refund notices. Relative times and notification states will follow actual feed data. |
| Analytics | The live market cards show the Development totals (IQD 0, TRY 0.00, and 0 bookings this week); the reference shows IQD 1,240,000, TRY 38,500, and 24 bookings. The live chart and busiest-fields list therefore have no nonzero bars/rows for this range. Live also adds a market-and-currency booking summary backed by `admin_market_booking_analytics`, below the reference's chart. The underlying chart is based on the current booking-list result and does not reproduce the prototype's sample series. |
| Activity | The live view contains actual redacted audit events, including the current sign-in session; the reference contains fictional approval/publication events. Unknown event types use a safe generic label. Live includes a Support filter; the reference's category pills omit it. Long event descriptions wrap more on phones. |
| Cities | Live lists the nine configured Development cities and their current field counts/availability. The reference lists five sample Iraq cities. City names and counts are based on Development settings. |
| Safety | The Development phone-code setting is off in this capture; the prototype toggle is on. The live panel includes the additional “Prepare successor codes” disclosure needed for the existing security workflow. The live access-code action opens its protected confirmation flow; the prototype shows only its button. Copy uses plain terms and avoids AAL2/TOTP wording. |

## Notes on data and behavior

- The empty states above are query-backed and correspond to no matching Development rows; they are not “unavailable” placeholders.
- Do not seed the reference's amounts, customers, reviews, cases, or chart bars into Development just to make screenshots look alike.
- Audit records are retained as security history. Sign-ins during the live capture therefore appear in Activity and are not deleted as test business records.
- The reference is a static HTML prototype. It cannot validate live authorization, audit redaction, database behavior, or end-to-end motion.
